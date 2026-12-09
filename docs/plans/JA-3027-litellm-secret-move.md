# JA-3027 — Move litellm Infisical secrets into the ja-ai-platform project

Status: **IN EXECUTION** (2026-07-27). Open questions resolved; §2 and §6 corrected below
against what the repos and the live cluster actually contain.

Related: JA-2998 (the litellm blue-green move, DONE). This is the follow-up secret migration.

## 1. Context

litellm now runs on `tools-prod-1` in the **ja-ai-platform** ArgoCD project + namespace
(the move is complete and serving live at `litellm.justadvancetechnology.dev`). Its Infisical secrets are
still scattered across the `ja` and `ja-platform` project slugs. Goal: consolidate all
litellm runtime secrets into the **ja-ai-platform** Infisical project so the secrets match
the app's home.

The 4 ArgoCD InfisicalSecret CRs to eventually repoint live in:
`aws/clusters/tools-prod-1/ja-ai-platform/litellm/` —
`infisical-secret-litellm.yaml`, `infisical-secret-litellm-apps.yaml`,
`infisical-secret-litellm-keywords.yaml`, `infisical-secret-vantage.yaml`.

## 2. Headline finding — these secrets are only PARTIALLY terraform-managed

Re-verified 2026-07-27 against the terragrunt repo (sparse checkout — read via `git archive`).
**Only 2 of the 23 keys are terraform-managed.**

- **Slice A — DB creds: DOES NOT EXIST.** The stack this plan originally named
  (`terragrunt/aws/ja-shared-dev/eu-west-1/litellm/infisical`) is not in the repo. The only
  litellm stack under `aws/ja-platform-tools-prod/eu-west-1/litellm/` is `rds-postgresql`,
  which provisions the DB/roles/grants but writes nothing to Infisical. The sibling
  `eu-west-1/infisical` stack maps **boundary** creds only. `DB_USERNAME` / `DB_PASSWORD` in the
  master secret are manual; `DB_HOST` / `DB_PORT` do not exist as secrets at all.
- **Slice B — Vertex + Gemini (`VERTEX_AI_SERVICE_ACCOUNT_JSON`, `GEMINI_API_KEY`):** real, and
  cleanly parameterized. `terragrunt/gcp/ja-ai-gateway/eu-west-1/llm-gateway/terragrunt.hcl`
  passes `infisical_project_slug` / `infisical_env_slug` / `infisical_secret_path` to module
  `ai-gateway/gcp` v0.2.1. Retarget = a 3-line input change.

Everything else is manual in Infisical: `PROXY_MASTER_KEY`, `LITELLM_MASTER_KEY`,
`LITELLM_SALT_KEY`, `DB_USERNAME/PASSWORD`, UI creds, `LANGFUSE_*`, `SENSITIVE_KEYWORDS_YAML`,
the 5 `xxx*` parked provider keys, the 5 live provider keys, and `vantage`.

Implication: the ticket's "this happens in terraform" premise is wrong. The move is an operator
copy for 21 keys plus a terragrunt input retarget for 2.

## 3. Constraints (verified)

- **Writer scope:** the `litellm-writer` Infisical identity is permission-scoped to
  `/apps/litellm/**` (path glob, project-independent). All terraform-written targets MUST live
  under `/apps/litellm/`.
- **Reader identity:** the ArgoCD `bba27dda-14f8-4287-a5e4-8179b21e6553` identity is
  `global-reader-prod`, already attached to every project incl. ja-ai-platform — so the CR
  repoint needs **no IAM change**.
- **Projects/folders** are defined via `terragrunt/config/project_*.yaml` →
  `terragrunt/saas/infisical/terragrunt.hcl`; the YAMLs set slugs but no folder paths.
- `terraform-saas-litellm` manages only per-agent **virtual keys** (already under
  ja-ai-platform `/apps/litellm/...`) — out of scope, leave alone.

## 4. Scope (decided with Advancetechie)

- Move EVERYTHING under ja-ai-platform: the master `litellm` secret (ja slug),
  `litellm-apps`, `litellm-keywords`.
- **`vantage` is a COPY**, not a move — it is SHARED with finops across all clusters. Copy the
  value into ja-ai-platform; leave the original in ja-platform untouched.

## 5. Source → target path map

All targets under `/apps/litellm/` (writer-scope requirement), matching the
`/apps/<app>/<component>` convention iris/jake already use.

| Secret | Source | Target (ja-ai-platform) | Op |
|---|---|---|---|
| `litellm` (master, 16 keys) | `ja` `/aws/multi-cloud-platform/eu-west-1/litellm` | `/apps/litellm/runtime` | MOVE |
| `litellm-apps` (7 → 6 keys) | `ja-platform` `/apps/multi-cloud-platform` | `/apps/litellm/providers` | MOVE (minus empty `MINIMAX_API_KEY`) |
| `litellm-sensitive-keywords` | n/a — source folder 404s | — | CR DELETED (value lives in master) |
| `vantage` (2 keys) | `ja-platform` `/apps/vantage` | `/apps/litellm/vantage` | COPY (leave original) |

`ja-ai-platform` already has an `/apps/litellm/` prefix (virtual-key folders) — the new
`runtime/providers/keywords/vantage` subfolders sit alongside, don't touch the key folders.

## 6. OPEN QUESTIONS — all resolved 2026-07-27

1. **DB_* retarget mechanism** — MOOT. No such stack exists (see §2). DB creds are manual.
2. **Manual-secret strategy** — **M1 chosen**: operator copy via `jas` admin for the 21 manual
   keys, terragrunt input retarget for Vertex + Gemini.
3. **`SENSITIVE_KEYWORDS_YAML` true location** — it lives in the **master `litellm` secret**
   (265 bytes). The `litellm-sensitive-keywords` CR was dead: 404 on
   `/apps/multi-cloud-platform/litellm-keywords`, status `Stopped`, no k8s secret produced, and
   its volume mount already commented out in `values.yaml`. **Decision: delete the CR.**
4. **Master key set** — enumerated via `jas --admin` and cross-checked against the live k8s
   secret. 16 keys: `DB_PASSWORD`, `DB_USERNAME`, `LANGFUSE_BASE_URL`, `LANGFUSE_PUBLIC_KEY`,
   `LANGFUSE_SECRET_KEY`, `LITELLM_MASTER_KEY`, `LITELLM_SALT_KEY`, `PROXY_MASTER_KEY`,
   `SENSITIVE_KEYWORDS_YAML`, `UI_PASSWORD`, `UI_USERNAME`, and 5 parked `xxx*` provider keys.
   `litellm-apps` = 7 keys, `vantage` = 2 keys.
5. **Cutover window** — **not needed.** Both secrets are consumed via `environmentSecrets`
   (envFrom) and the operator reports `0 deployments which are ready to be auto redeployed`, so
   repointing the CRs cannot disturb running pods. Risk only materializes at the next pod
   restart, which we control. **Decision: repoint, hash-verify, then deliberate rolling restart.**

### 6b. Extra finding — MINIMAX_API_KEY
`MINIMAX_API_KEY` is **empty (len=0)** at source and the Infisical API rejects empty values
(`400 invalid_request: ... value are required properties`), so it cannot be reproduced in the
target. `values.yaml` referenced `os.environ/MINIMAX_API_KEY` for the `minimax/*` group, which
therefore has never resolved. **Decision: comment out the `minimax/*` model group**, re-enable
after the key is rotated. The real (leaked) value is parked as `xxxMINIMAX_API_KEY` in master.

## 7. Execution log / outline

Values must exist + be verified in ja-ai-platform BEFORE the CRs repoint. They are.

1. **[DONE] Create target folders** — `/apps/litellm/{runtime,providers,vantage}` in
   `ja-ai-platform` prod, alongside the existing agent virtual-key folders.
2. **[DONE] Reference check** — compared raw vs `--expand-references` digests for every source
   key. No `${...}` cross-project references anywhere, so a raw copy is safe.
3. **[DONE] Copy 21 manual keys** via `jas --admin`, values piped shell-side, never printed and
   never written to disk. `MINIMAX_API_KEY` rejected (empty) → see §6b.
4. **[DONE] Byte-exactness verified** with salted HMAC-SHA256 digests (random per-session salt).
   runtime 16/16, vantage 2/2, providers 6/6 copied. `VERTEX_AI_SERVICE_ACCOUNT_JSON` lost one
   trailing newline on first copy (2391 → 2390 bytes); caught via length compare, fixed with
   `jas secrets update`, re-verified byte-exact.
5. **[DONE] End-to-end proof** — digests of the **live k8s `litellm` secret** match the new
   `/apps/litellm/runtime` folder exactly, 16 of 16.
6. **[DONE] Reader-identity proof** — no precedent existed for identity
   `bba27dda-14f8-4287-a5e4-8179b21e6553` reading `ja-ai-platform` prod (apps-dev-1 CRs use
   `47f1be64…` + `dev`). Applied a throwaway probe InfisicalSecret on tools-prod-1: synced `OK`,
   derived all 16 keys, digests identical to live. Probe deleted.
7. **[DONE] Repoint the 3 live CRs + delete the dead one** — `projectSlug` +`secretsPath` per §5,
   `infisical-secret-litellm-keywords.yaml` removed from git and from `kustomization.yaml`,
   `minimax/*` group commented out in `values.yaml`. yamllint clean, `kubectl kustomize` renders
   the new scopes. Branch → /review → PR → admin-merge (ArgoCD-repo rule).
8. **[PENDING] Verify post-merge** — derived k8s secrets keep identical key sets + digests
   (esp. `PROXY_MASTER_KEY` + `LITELLM_SALT_KEY`), then a deliberate rolling restart, then
   `litellm.justadvancetechnology.dev` health 200 + a real virtual key validates.
9. **[PENDING] Retarget terragrunt** — `gcp/ja-ai-gateway/eu-west-1/llm-gateway/terragrunt.hcl`
   inputs → `ja-ai-platform` / `/apps/litellm/providers`. Separate PR in the terragrunt repo,
   after step 8. Terraform will create the 2 keys at the new path and destroy them at the old one;
   because the derived secret is envFrom-only, a brief gap has no live impact.
10. **[PENDING] Clean up old sources** — after a soak, remove the old `ja` /
    `ja-platform` litellm entries. **NOT `vantage`** — shared with finops.

## 8. Verification summary
- Digests are salted HMAC-SHA256 with a per-session random salt, so nothing reusable is written
  down. Secret values are never printed.
- Pre-change baseline captured for all 3 derived k8s secrets (16 + 7 + 2 keys).
- Post-repoint: identical key sets and digests (providers minus `MINIMAX_API_KEY` by design),
  pods restarted cleanly, `litellm.justadvancetechnology.dev` 200 + real key auth OK.
- RDS untouched throughout, so spend logs / virtual keys are unaffected by construction.

## 9. Rollback
- Before cleanup (§7.5), the old secret sources still exist → rollback = revert the CR-repoint PR
  (CRs point back at `ja`/`ja-platform`), operator re-syncs old values. Safe.
- After cleanup, rollback requires re-creating the old entries → do NOT clean up until green is
  confirmed stable on the new secrets for a soak period.

## 10. Security follow-up (separate)
A live `MINIMAX_API_KEY` value is pasted in an Infisical **comment field**. Rotate it and do NOT
carry the comment across in the move. Track as its own security ticket.

---
Draft spec with fuller trace was generated at
`scratchpad/JA-3027-secret-move-spec.md` during planning (session-local, not persisted).
