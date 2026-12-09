#!/usr/bin/env bash

# Script to validate that no two different projects within the same cloud provider
# (aws or ovh) share the same ApplicationSet template name pattern.
#
# A duplicate name pattern causes ArgoCD ownership conflicts:
# - Both ApplicationSets generate Applications with identical names
# - The second ApplicationSet cannot sync because resources are already
#   owned by the first (FailOnSharedResource=true)
#
# Cross-provider duplicates (same project on both aws AND ovh) are intentional
# and are NOT flagged — they run on separate ArgoCD instances with no overlap.

set -euo pipefail

FAILED=0
TMP_FILE="$(mktemp)"
trap 'rm -f "$TMP_FILE"' EXIT

echo "Checking for duplicate ApplicationSet name patterns..."
echo "======================================================"

for appset_file in aws/projects/*/application-set.yaml ovh/projects/*/application-set.yaml; do
    [[ -f "$appset_file" ]] || continue

    provider=$(echo "$appset_file" | cut -d'/' -f1)   # aws or ovh
    project=$(echo "$appset_file" | cut -d'/' -f3)    # project folder name

    # Extract non-commented template.metadata.name strings that use clusterAlias.
    # Matches strings like: "{{ .values.clusterAlias }}-jatproj96-{{ .path.basename }}"
    while IFS= read -r name_template; do
        [[ -z "$name_template" ]] && continue
        printf '%s\t%s\t%s\n' "$provider" "$name_template" "$project" >> "$TMP_FILE"
    done < <(
        grep -v '^[[:space:]]*#' "$appset_file" \
            | grep -E '^[[:space:]]*name:[[:space:]]*"' \
            | grep '{{ .values.clusterAlias }}-' \
            | sed -E 's/^[[:space:]]*name:[[:space:]]*(".*")/\1/' \
            || true
    )
done

echo ""

# Detect collisions:
# Same provider + same name_template used by more than one distinct project.
while IFS=$'\t' read -r provider name_template projects; do
    echo "COLLISION [$provider]: $name_template"
    first=1
    for p in $projects; do
        if [[ $first -eq 1 ]]; then
            echo "  Used by: $p"
            first=0
        else
            echo "  Also used by: $p"
        fi
    done
    echo ""
    FAILED=1
done < <(
    awk -F '\t' '
        {
            key = $1 FS $2
            proj = $3
            if (!seen[key, proj]++) {
                projects[key] = projects[key] " " proj
                counts[key]++
            }
            provider[key] = $1
            tmpl[key] = $2
        }
        END {
            for (k in counts) {
                if (counts[k] > 1) {
                    gsub(/^ /, "", projects[k])
                    print provider[k] "\t" tmpl[k] "\t" projects[k]
                }
            }
        }
    ' "$TMP_FILE"
)

if [[ $FAILED -eq 1 ]]; then
    echo "ERROR: Duplicate ApplicationSet name patterns detected."
    echo ""
    echo "Two different projects within the same provider cannot share the same"
    echo "ApplicationSet template name — this causes ArgoCD ownership conflicts."
    echo ""
    echo "To fix: assign each conflicting project a unique code."
    echo "Look up the correct code in the Notion Platform Projects database or ask in #group-ja."
    echo ""
    exit 1
else
    echo " No duplicate ApplicationSet name patterns found."
    exit 0
fi
