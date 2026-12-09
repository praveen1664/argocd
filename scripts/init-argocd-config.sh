#!/bin/bash

# This script is superseded by JAS, which generates the same files through a
# reviewed PR instead of a local commit, and doesn't carry this script's own
# history of bugs (see git log). Print a pointer every run rather than
# deleting the script outright, since it's still a working fallback.
print_jas_notice() {
  echo "Note: this script is deprecated. Use JAS instead:"
  echo "  https://ja-platform.aws.prod-justadvancetechnology.xyz"
  echo "Ask the JAS bot (web chat above, or Slack/Linear) to create the project for you."
  echo "There is no separate CLI command for this -- JAS handles it end to end and opens the PR."
  echo
}

# Show usage help
show_help() {
  echo "Usage:"
  echo "  $0 --new"
  echo
  echo "    Interactive mode - prompts for provider, org_group, project_name and project_code"
  echo "OR"
  echo
  echo "  $0 --provider aws|ovh --group alpha|ja|bravo \\"
  echo "    --project gasolina|yokai|sierra|etc --project-code JATPROJ111|jat-proj-123"
  echo
  echo "    Non-interactive mode - uses provided arguments directly"
  echo "    See Notion Projects page for project codes"
  echo
  echo "Options:"
  echo "  -h, --help  Show this help message"
  echo "  --new       Create new project in interactive mode"
  exit 0
}

# Parse command line arguments
parse_arguments() {
  while [[ $# -gt 0 ]]; do
    case $1 in
      --provider)
        provider="$2"
        shift 2
        ;;
      --group)
        group="$2"
        shift 2
        ;;
      --project)
        project="$2"
        shift 2
        ;;
      --project-code)
        project_code="$2"
        shift 2
        ;;
      --cluster)
        cluster="$2"
        shift 2
        ;;
      --new)
        interactive_mode=true
        shift
        ;;
      -h|--help)
        show_help
        ;;
      *)
        echo "Unknown parameter: $1"
        show_help
        exit 1
        ;;
    esac
  done
}

# Handle interactive mode
interactive_mode() {
  echo "Select provider:"
  select provider in aws ovh; do
    if [[ -n "$provider" ]]; then
      break
    fi
  done

  echo "Select group:"
  select group in ja alpha bravo advancetechie2 advancetechie3 advancetechie7 advancetechie1; do
    if [[ -n "$group" ]]; then
      break
    fi
  done

  read -p "Enter project name (e.g. gasolina, yokai, sierra): " project
  read -p "Enter project code (e.g. JATPROJ111): " project_code

  echo "Select cluster:"
  select cluster in apps-dev-1 apps-prod-1 apps-staging-1 tools-prod-1; do
    if [[ -n "$cluster" ]]; then
      break
    fi
  done
}

# Validate all inputs
validate_inputs() {
  if [[ -z "$provider" || -z "$group" || -z "$project" || -z "$project_code" ]]; then
    echo "Error: All fields are required"
    exit 1
  fi

  # Convert project code to lowercase and remove dashes
  project_code=$(echo "$project_code" | tr '[:upper:]' '[:lower:]' | tr -d '-')

  # Validate provider
  if [[ ! "$provider" =~ ^(aws|ovh)$ ]]; then
    echo "Error: Invalid provider. Must be one of: aws, ovh"
    exit 1
  fi

  # Validate cluster
  if [[ ! "$cluster" =~ ^(apps-dev-1|apps-prod-1|apps-staging-1|tools-prod-1)$ ]]; then
    echo "Error: Invalid cluster. Must be one of: apps-dev-1, apps-prod-1, apps-staging-1, tools-prod-1"
    exit 1
  fi
}

# Create namespace directory and file
create_namespace() {
  local provider=$1
  local group=$2
  local project=$3
  local cluster=$4
  local project_code=$5

  # Convert project code from xxxyyynn to xxx-yyy-nn
  project_code_label=$(echo "$project_code" | sed 's/\(.\{3\}\)\(.\{3\}\)\(.\{2\}\)/\1-\2-\3/')

  local namespace_dir="${provider}/clusters/${cluster}/${group}-${project}/namespaces-config"
  mkdir -p "${namespace_dir}"

  cat > "${namespace_dir}/namespace.yaml" << EOF
---
apiVersion: v1
kind: Namespace
metadata:
    name: ${group}-${project}
    annotations:
      argocd.argoproj.io/sync-options: Prune=false
    labels:
      ProjectCode: ${project_code_label}
EOF
}

create_artifactory_secret() {
  local provider=$1
  local group=$2
  local project=$3
  local cluster=$4

  local namespace_dir="${provider}/clusters/${cluster}/${group}-${project}/namespaces-config"
  mkdir -p "${namespace_dir}"

  local identity_id
  local env_slug
  if [[ "$cluster" == "apps-dev-1" ]]; then
    identity_id="47f1be64-7f5d-4360-bbaf-2ffbbfe2ac78"
    env_slug="dev"
  elif [[ "$cluster" == "apps-staging-1" ]]; then
    identity_id="2ee5b5fb-fcb6-4b41-a97d-8e63f62ea506"
    env_slug="staging"
  else
    identity_id="bba27dda-14f8-4287-a5e4-8179b21e6553"
    env_slug="prod"
  fi

  cat > "${namespace_dir}/artifactory-secret.yaml" << EOF
---
apiVersion: secrets.infisical.com/v1alpha1
kind: InfisicalSecret
metadata:
  name: artifactory-secret
  namespace: ${group}-${project}
spec:
  resyncInterval: 60
  authentication:
EOF

  # Add authentication based on provider
  if [[ "$provider" == "ovh" ]]; then
    cat >> "${namespace_dir}/artifactory-secret.yaml" << EOF
    universalAuth:
      credentialsRef:
          secretName: universal-auth-credentials
          secretNamespace: infisical
EOF
  elif [[ "$provider" == "aws" ]]; then
    cat >> "${namespace_dir}/artifactory-secret.yaml" << EOF
    awsIamAuth:
      identityId: ${identity_id}
EOF
  else
  print "Unsupported provider: ${provider}"
  exit 1
EOF
  fi

  # Add the rest of the file
  cat >> "${namespace_dir}/artifactory-secret.yaml" << EOF
      secretsScope:
        projectSlug: ${group}
        envSlug: ${env_slug}
        secretsPath: "/artifactory/viewer/docker"
        recursive: true
  managedKubeSecretReferences:
    - secretName: artifactory-secret
      secretNamespace: ${group}-${project}
      creationPolicy: Owner
      secretType: kubernetes.io/dockerconfigjson
EOF
}

# Main configuration generation logic
init_argocd_config() {
  local provider=$1
  local group=$2
  local project=$3
  local project_code=$4
  local cluster=$5

  # Create the project directory if it doesn't exist
  local script_dir="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"
  project_dir="${script_dir}/../${provider}/projects/${group}-${project}"
  mkdir -p "${project_dir}"

  # Set cluster name pattern based on provider
  local dev_cluster
  local gpu_dev_cluster
  local staging_cluster
  local prod_cluster

  case $provider in
    aws)
      dev_cluster="eks-jatproj81-apps-dev-euwe1-1"
      staging_cluster="eks-jatproj81-apps-staging-euwe1-1"
      prod_cluster="eks-jatproj81-apps-prod-euwe1-1"
      ;;
    ovh)
      dev_cluster="ovh-jatproj81-apps-dev-fr-1"
      staging_cluster="ovh-jatproj81-apps-staging-fr-1"
      prod_cluster="ovh-jatproj81-apps-prod-fr-1"
      ;;
    *)
      echo "Unsupported provider: ${provider}"
      exit 1
      ;;
  esac

  # Generate app-project.yaml
  cat > "${project_dir}/app-project.yaml" << EOF
---
apiVersion: argoproj.io/v1alpha1
kind: AppProject
metadata:
  annotations:
    argocd.argoproj.io/sync-options: PruneLast=true
    argocd.argoproj.io/sync-wave: "-2"
  name: ${group}-${project}
  namespace: argocd
spec:
  clusterResourceWhitelist:
  - group: '*'
    kind: '*'
  description: ${group}-${project} project
  destinations:
  - namespace: '${group}-${project}'
    server: '*'
  namespaceResourceWhitelist:
  - group: '*'
    kind: '*'
  sourceRepos:
  - '*'
  roles:
    - name: admin
      description: Admin privileges to manage applications
      policies:
        - p, proj:${group}-${project}:admin, applications, *, ${group}-${project}/*, allow
        - p, proj:${group}-${project}:admin, logs, get, ${group}-${project}/*, allow
        - p, proj:${group}-${project}:admin, exec, create, ${group}-${project}/*, allow
      groups:
        - role_${group}_devops
        - role_ja_bros
    - name: developer
      description: Developer privileges to manage dev applications
      policies:
        - p, proj:${group}-${project}:developer, applications, get, ${group}-${project}/*-dev-*, allow
        - p, proj:${group}-${project}:developer, logs, get, ${group}-${project}/*-dev-*, allow
        - p, proj:${group}-${project}:developer, exec, create, ${group}-${project}/*-dev-*, allow
      groups:
        - role_${group}_developer
EOF

  # Generate application-set.yaml
  {
    cat << EOF
---
apiVersion: argoproj.io/v1alpha1
kind: ApplicationSet
metadata:
  name: ${group}-${project}
  namespace: argocd
  annotations:
    argocd.argoproj.io/sync-wave: "0"
spec:
  goTemplate: true
  goTemplateOptions: [ "missingkey=error" ]
  generators:
    - git:
        repoURL: https://github.com/justadvancetechnology/argocd.git
        revision: main
        directories:
          - path: ${provider}/clusters/apps-dev-1/${group}-${project}/*
        values:
          clusterName: "${dev_cluster}"
          clusterAlias: "apps-dev-1"
    - git:
        repoURL: https://github.com/justadvancetechnology/argocd.git
        revision: main
        directories:
          - path: ${provider}/clusters/apps-staging-1/${group}-${project}/*
        values:
          clusterName: "${staging_cluster}"
          clusterAlias: "apps-stg-1"
    - git:
        repoURL: https://github.com/justadvancetechnology/argocd.git
        revision: main
        directories:
          - path: ${provider}/clusters/apps-prod-1/${group}-${project}/*
        values:
          clusterName: "${prod_cluster}"
          clusterAlias: "apps-prd-1"
EOF

    # Add tools-prod-1 generator for OVH provider when cluster is tools-prod-1
    if [[ "$provider" == "ovh" && "$cluster" == "tools-prod-1" ]]; then
      cat << EOF
    - git:
        repoURL: https://github.com/justadvancetechnology/argocd.git
        revision: main
        directories:
          - path: ${provider}/clusters/tools-prod-1/${group}-${project}/*
        values:
          clusterName: "in-cluster"
          clusterAlias: "tools-prd-1"
EOF
    fi

    cat << EOF

  template:
    metadata:
      name: "{{ .values.clusterAlias }}-${project_code}-{{ .path.basename }}"
      namespace: argocd
    spec:
      project: "${group}-${project}"
      source:
        repoURL: https://github.com/justadvancetechnology/argocd.git
        targetRevision: main
        path: "{{.path.path}}"
      destination:
        name: "{{ .values.clusterName }}"
        namespace: "${group}-${project}"
      syncPolicy:
        automated:
          allowEmpty: false
          selfHeal: true
          prune: true
        syncOptions:
          - CreateNamespace=true
          - ApplyOutOfSyncOnly=true
          - ServerSideApply=true
          - PruneLast=true
        retry:
          limit: 3
          backoff:
            duration: 5s
            factor: 2
            maxDuration: 3m
  syncPolicy:
    applicationsSync: create-update
    preserveResourcesOnDeletion: false
EOF
  } > "${project_dir}/application-set.yaml"
  echo "ArgoCD configuration files generated successfully in ${project_dir}/"
}

# Main script execution
main() {
  print_jas_notice

  # Initialize variables
  local interactive_mode=false
  local provider=""
  local group=""
  local project=""
  local project_code=""
  local cluster="apps-dev-1"

  # Check for help flag
  if [[ "$1" == "-h" || "$1" == "--help" ]]; then
    show_help
  fi

  # Parse arguments
  parse_arguments "$@"

  if [[ "$interactive_mode" == true ]]; then
    interactive_mode
  else
    # Non-interactive mode validation
    if [[ -z "$provider" || -z "$group" || -z "$project" || -z "$project_code" ]]; then
      echo "Error: Missing required parameters"
      show_help
      exit 1
    fi
  fi

  validate_inputs
  # Call init argocd function with parsed arguments
  init_argocd_config "$provider" "$group" "$project" "$project_code" "$cluster"
  # Create namespace directory and namespace yaml file
  create_namespace "$provider" "$group" "$project" "$cluster" "$project_code"
  # Create artifactory secret
  create_artifactory_secret "$provider" "$group" "$project" "$cluster"
}

# Execute main function
main "$@"
