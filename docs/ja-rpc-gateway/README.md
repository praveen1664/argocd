# ja-rpc-gateway Runbook

## Overview

The `ja-rpc-gateway` is Just Advance Technology's multi-cloud EVM RPC gateway, built on [eRPC](https://github.com/erpc/erpc). It provides authenticated, load-balanced access to blockchain networks through a combination of premium providers (Alchemy, dRPC, QuickNode) and public endpoints, with circuit-breaker and hedging failsafe policies.

## Architecture

### Components

| Component | Purpose |
|---|---|
| `erpc` | Core eRPC gateway — handles request routing, load balancing, failsafe |
| `erpc-repository` | Python HTTP server serving `repository.json` — public RPC endpoint registry |
| `erpc-redis-db` | Redis cache for finalized block responses (OVH only) |
| `erpc-public-nodes` | Public-facing eRPC instance using only the repository (OVH staging only) |
| `chainbench` | Performance benchmarking tool (OVH staging only, disabled by default) |

### Environments

| Cloud | Cluster | Environment | Projects |
|---|---|---|---|
| AWS | `apps-staging-1` | Staging | `main` |
| AWS | `apps-prod-1` | Production | `main` |
| OVH | `apps-staging-1` | Staging | `main` |
| OVH | `apps-prod-1` | Production | 12 projects |

### Deployment Flow

ArgoCD ApplicationSets watch the cluster directories → kustomize renders a `erpc-config` ConfigMap from `configmaps/erpc.yaml` → the `erpc` Deployment mounts it at `/erpc.yaml` → an init container (`config-validator`) validates the config before the main container starts.

### Project Config Build Process

Each environment keeps individual project YAML files under `erpc/projects/`. The `configmaps/erpc.yaml` is a **generated** file produced by merging all project files:

```
erpc/projects/main.yaml        ─┐
erpc/projects/smbc.yaml         ├─ make build-config ──▶ configmaps/erpc.yaml
erpc/projects/sidecar.yaml     ─┘
```

Always commit both the project file changes **and** the updated `configmaps/erpc.yaml`.

---

## Secrets & Infisical

Secrets are managed via the Infisical operator. Infisical project: **`ja`**.

| Kubernetes Secret | Infisical Path | Purpose |
|---|---|---|
| `rpc-gateway-secrets` | `/apps/rpc-gateway` *(recursive)* | Catch-all; used by AWS clusters |
| `rpc-gateway-erpc-auth-tokens` | `/apps/rpc-gateway/erpc-auth-tokens` | Auth tokens per eRPC project |
| `rpc-gateway-alchemy-api-keys` | `/apps/rpc-gateway/alchemy-api-keys` | Alchemy API keys |
| `rpc-gateway-drpc-api-keys` | `/apps/rpc-gateway/drpc-api-keys` | dRPC API keys |
| `rpc-gateway-quicknode-api-keys` | `/apps/rpc-gateway/quicknode-api-keys` | QuickNode endpoint names + API keys |
| `rpc-gateway-redis-db-secrets` | `/apps/rpc-gateway/redis-db` | Redis connection URI |

> **Sync delay:** The Infisical operator syncs every **60 seconds** (`resyncInterval: 60`). Always add secrets to Infisical **at least 1 minute before** deploying a config that references them — the `config-validator` init container will crash-loop if an environment variable is missing.

### Premium Provider API Key Naming Convention

Keys follow the pattern `{CLIENT_GROUP}_{PROVIDER}_{TYPE}`:

| Client Group | Alchemy | dRPC | QuickNode |
|---|---|---|---|
| `SMBC` | `SMBC_ALCHEMY_API_KEY` | `SMBC_DRPC_API_KEY` | — |
| `DELTA_DVN` | `DELTA_DVN_ALCHEMY_API_KEY` | `DELTA_DVN_DRPC_API_KEY` | — |

---

## How-to: Update eRPC Version

The eRPC image version is set in **two places** in each `values.yaml` and must be kept in sync:

```yaml
# {cloud}/clusters/{env}/ja-rpc-gateway/erpc/values.yaml
image:
  tag: "0.0.59"                          # ← update here

initContainers:
  - name: config-validator
    image: ghcr.io/erpc/erpc:0.0.59      # ← and here (must match image.tag)
```

**Steps:**

1. For each of the 4 environments, update both fields in `values.yaml`:
   - `aws/clusters/apps-staging-1/ja-rpc-gateway/erpc/values.yaml`
   - `aws/clusters/apps-prod-1/ja-rpc-gateway/erpc/values.yaml`
   - `ovh/clusters/apps-staging-1/ja-rpc-gateway/erpc/values.yaml`
   - `ovh/clusters/apps-prod-1/ja-rpc-gateway/erpc/values.yaml`
2. Commit and open a PR. ArgoCD will roll out the new image.

> The init container uses the same binary to run `erpc-server validate` before the main container starts. If the versions differ, the binary's CLI flags may be incompatible with the config format.

---

## How-to: Add/Edit/Delete an eRPC Project

### Adding a New Project

**Step 1 — Create the secret in Infisical (do this first)**

1. Open Infisical → project `ja` → environment `staging` or `prod`
2. Navigate to path `/apps/rpc-gateway/erpc-auth-tokens`
3. Add a new secret: `ERPC_AUTH_TOKEN_<PROJECT_ID_UPPER_SNAKE>` with a randomly generated secure value
4. **Wait at least 1 minute** before proceeding to let the Infisical operator sync the K8s secret `rpc-gateway-erpc-auth-tokens`

**Step 2 — Create the project YAML file**

Create `{cloud}/clusters/{env}/ja-rpc-gateway/erpc/projects/<project-id>.yaml`:

```yaml
id: "<project-id>"
auth:
  strategies:
    - type: secret
      secret:
        value: >-
          ${ERPC_AUTH_TOKEN_<PROJECT_ID_UPPER_SNAKE>}
networkDefaults:
  failsafe:
    - matchMethod: "*"
      timeout:
        duration: 5s
      retry:
        maxAttempts: 3
        delay: 0ms
      hedge:
        quantile: 0.90
        delay: 50ms
networks:
  - alias: <network-alias>    # e.g. ethereum
    evm:
      chainId: <chainId>      # e.g. 1
upstreamDefaults:
  type: evm
  failsafe:
    - matchMethod: "*"
      timeout:
        duration: 1s
      circuitBreaker:
        failureThresholdCount: 50
        failureThresholdCapacity: 100
        halfOpenAfter: 15m
        successThresholdCount: 8
        successThresholdCapacity: 10
upstreams:
  - id: <provider>-<chain>
    endpoint: https://<provider-endpoint>/${API_KEY_ENV_VAR}
    evm:
      chainId: <chainId>
```

**Step 3 — Rebuild and commit**

```bash
cd {cloud}/clusters/{env}/ja-rpc-gateway/erpc
make build-config
```

Commit **both** the new `projects/<project-id>.yaml` and the updated `configmaps/erpc.yaml`.

### Editing an Existing Project

1. Edit `projects/<project-id>.yaml`
2. Run `make build-config` from the `erpc/` directory
3. Commit both files

### Deleting a Project

1. Delete `projects/<project-id>.yaml`
2. Run `make build-config`
3. Commit both the deleted file and the updated `configmaps/erpc.yaml`
4. Optionally: remove the `ERPC_AUTH_TOKEN_<PROJECT>` from Infisical after the deployment rolls out

---

## How-to: Add/Edit/Delete an eRPC Project's Upstream

Upstreams are defined in the `upstreams:` array within a project YAML file (`projects/<project-id>.yaml`).

### Standard Premium Upstream

```yaml
upstreams:
  - id: <provider>-<chain>             # e.g. alchemy-eth-mainnet
    endpoint: https://<host>/${API_KEY_ENV_VAR}
    evm:
      chainId: <chainId>
```

Common endpoint patterns:

| Provider | Endpoint Pattern |
|---|---|
| Alchemy | `https://eth-mainnet.g.alchemy.com/v2/${CLIENT_GROUP_ALCHEMY_API_KEY}` |
| dRPC | `https://lb.drpc.live/ethereum/${CLIENT_GROUP_DRPC_API_KEY}` |
| QuickNode | `https://${CLIENT_GROUP_QUICKNODE_ENDPOINT_NAME}.quiknode.pro/${CLIENT_GROUP_QUICKNODE_API_KEY}` |
| Just Advance Technology archive | `http://mainnet-archive.justadvancetechnology.io:8545` |

### Public Repository Fallback Upstream

To route requests through the public endpoint registry for chains not covered by premium upstreams:

```yaml
upstreams:
  - endpoint: repository://erpc-repository.justadvancetechnology.io/repository.json
    ignoreMethods:
      - eth_newFilter
      - eth_newBlockFilter
      - eth_newPendingTransactionFilter
      - eth_getFilterChanges
      - eth_uninstallFilter
```

> The `ignoreMethods` list excludes filter-based subscriptions since public endpoints typically do not support stateful filter objects.

### Adding a New API Key for Upstreams

If the new upstream requires an API key that doesn't exist yet:

1. Determine the client group prefix (see [naming convention](#premium-provider-api-key-naming-convention))
2. Add the key to the corresponding Infisical path:
   - Alchemy: `/apps/rpc-gateway/alchemy-api-keys`
   - dRPC: `/apps/rpc-gateway/drpc-api-keys`
   - QuickNode: `/apps/rpc-gateway/quicknode-api-keys`
3. **Wait ≥1 minute** for sync
4. If the corresponding K8s secret (`rpc-gateway-alchemy-api-keys`, etc.) is not already in the pod's `envFrom`, add it to `erpc/values.yaml`:
   ```yaml
   envFrom:
     - secretRef:
         name: rpc-gateway-alchemy-api-keys   # add if missing
   ```

### Applying Upstream Changes

After editing any `projects/*.yaml`:

```bash
cd {cloud}/clusters/{env}/ja-rpc-gateway/erpc
make build-config
```

Commit both the project file and `configmaps/erpc.yaml`.

---

## How-to: Add/Edit/Delete Public Upstreams from eRPC Registry

The `erpc-repository` component serves a JSON file containing public RPC endpoints organized by chain ID. This file is the source for the `repository://` upstream type used in eRPC projects.

**File location:** `{cloud}/clusters/{env}/ja-rpc-gateway/erpc-repository/configmaps/repository.json`

### File Format

```json
{
  "<chainId>": {
    "chainId": <numeric_chainId>,
    "endpoints": [
      "https://rpc1.example.com",
      "https://rpc2.example.com"
    ]
  }
}
```

### Adding an Endpoint

1. Verify the endpoint works and returns the correct chain ID:
   ```bash
   curl -X POST -H "Content-Type: application/json" \
     -d '{"jsonrpc":"2.0","method":"eth_chainId","params":[],"id":1}' \
     https://your-rpc-endpoint.example.com
   ```
2. Open `repository.json` and locate the target chain ID entry
3. Append the URL to the `endpoints` array

### Adding a New Chain

If the chain does not yet exist in the file, add a new entry:

```json
"<chainId>": {
  "chainId": <numeric_chainId>,
  "endpoints": [
    "https://rpc.example.com"
  ]
}
```

### Removing an Endpoint

1. Remove the URL from the `endpoints` array
2. If the chain has no remaining endpoints, remove the entire chain entry

### Scope

The `repository.json` is **maintained separately per environment per cloud provider**. Update the file in every relevant environment if the change should apply broadly:

- `aws/clusters/apps-staging-1/ja-rpc-gateway/erpc-repository/configmaps/repository.json`
- `aws/clusters/apps-prod-1/ja-rpc-gateway/erpc-repository/configmaps/repository.json`
- `ovh/clusters/apps-staging-1/ja-rpc-gateway/erpc-repository/configmaps/repository.json`
- `ovh/clusters/apps-prod-1/ja-rpc-gateway/erpc-repository/configmaps/repository.json`

After committing, ArgoCD will automatically redeploy the `erpc-repository` pod with the updated file.
