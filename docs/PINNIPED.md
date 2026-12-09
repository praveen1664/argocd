# Pinniped Authentication for Kubernetes Clusters

This document describes how to use Pinniped for kubectl authentication across all Kubernetes clusters (AWS and OVH).

## Overview

Pinniped provides a unified authentication experience:

```
┌─────────────────────────────────────────────────────────────────────────┐
│                        Pinniped Supervisor                              │
│                         (aws/tools-prod-1)                              │
│                                                                         │
│  ┌────────────┐     ┌─────────────┐     ┌──────────────────┐            │
│  │   Okta     │────▶│  Supervisor │────▶│  Issues Tokens   │            │
│  │  (OIDC)    │     │             │     │  (with groups)   │            │
│  └────────────┘     └─────────────┘     └──────────────────┘            │
└─────────────────────────────────────────────────────────────────────────┘
                              │
         ┌────────────────────┼────────────────────┐
         │                    │                    │
         ▼                    ▼                    ▼
    ┌─────────┐         ┌─────────┐         ┌─────────┐
    │Concierge│         │Concierge│         │Concierge│
    │apps-dev │         │apps-prod│         │  ovh    │
    └─────────┘         └─────────┘         └─────────┘
```

## Prerequisites

- Pinniped CLI installed on your machine
- Access to Okta (you'll authenticate via your Okta credentials)
- Appropriate group membership in Okta

## Installation

### macOS

```bash
brew install vmware/pinniped/pinniped-cli
```

### Generic Linux

```bash
# Download the latest release
curl -LO https://get.pinniped.dev/latest/pinniped-cli-linux-amd64
chmod +x pinniped-cli-linux-amd64
sudo mv pinniped-cli-linux-amd64 /usr/local/bin/pinniped
```

### Arch

Available in the [AUR as `pinniped-bin`](https://aur.archlinux.org/packages/pinniped-bin):

```shell
yay -Syu pinniped-bin
```

### Windows

```powershell
# Download from https://get.pinniped.dev/latest/pinniped-cli-windows-amd64.exe
# Rename to pinniped.exe and add to PATH
```

### Manual

See the [official installation instructions](https://pinniped.dev/docs/howto/install-cli/) or download directly from
[GitHub releases](https://github.com/vmware/pinniped/releases).

## Getting Started

### Step 1: Update the kubeconfig file


#### Option 1 (recommender): overwrite your existing kubeconfig file

```bash
cp kubeconfigs/pinniped-kubeconfig.example.yaml ~/.kube/config
```

#### Option 2: have a separate kubeconfig file for pinniped
Copy the example kubeconfig to your local kube config directory:

```bash
# Copy to your ~/.kube directory
cp kubeconfigs/pinniped-kubeconfig.example.yaml "$HOME/.kube/pinniped-config.yaml"

# Set it as your kubeconfig
export KUBECONFIG="$HOME/.kube/pinniped-config.yaml"

# Or merge it with your existing config
# Usually you don't want to do this, as it will duplicate a few of
# the clusters.
KUBECONFIG="$HOME/.kube/config:kubeconfigs/pinniped-kubeconfig.example.yaml" kubectl config view --flatten > "$HOME/.kube/config.tmp" && mv "$HOME/.kube/config.tmp" "$HOME/.kube/config"
```

### Step 2: Use the Kubeconfig

```bash
# List available contexts
kubectl config get-contexts

# Switch to a cluster
kubectl config use-context aws-apps-dev-1
# Specify the namespace
kubectl config set-context --current --namespace=advancetechie3-india
```

### Step 3: Authenticate

When you run your first kubectl command, Pinniped will:
1. Open your browser to Okta
2. Prompt you to login
3. Return a token to the CLI
4. Cache the token for future requests


## Permission Levels

Your access is determined by your Okta group membership, for example:

| Okta Group | Namespace Access | Permissions |
|------------|-----------------|-------------|
| `role_advancetechie3_devops` | `advancetechie3-*` | namespace-admin |
| `role_advancetechie3_developer` | `advancetechie3-*` | namespace-developer |
| `role_advancetechie3_intern` | `advancetechie3-*` | namespace-readonly |
| `role_ja_platform_devops` | All namespaces | namespace-admin |
| `role_ja_bros` | All namespaces | namespace-admin |

### What Each Permission Level Allows

**namespace-admin** (devops groups):
- View, create, update, delete pods, deployments, services, etc.
- Exec into pods
- View logs
- Port-forward

**namespace-developer** (developer groups):
- View pods, deployments, services, etc.
- Exec into pods
- View logs
- Port-forward

**namespace-readonly** (viewer groups):
- View pods, deployments, services, etc.
- View logs only

## Available Clusters

| Cluster | Environment |
|---------|-------------|
| `aws-apps-dev-1` | Development (AWS) |
| `aws-apps-staging-1` | Staging (AWS) |
| `aws-apps-prod-1` | Production (AWS) |
| `aws-tools-prod-1` | Production (AWS) |
| `ovh-apps-dev-1` | Development (OVH) |
| `ovh-gpu-dev-1` | Development (OVH) |
| `ovh-apps-staging-1` | Staging (OVH) |
| `ovh-apps-prod-1` | Production (OVH) |
| `ovh-tools-prod-1` | Production (OVH) |


## Troubleshooting

```
> kubectl get pods -n group-project
Error from server (Forbidden): pods is forbidden: User "XXX@justadvancetechnology.io" cannot list resource "pods" in API group "" in the namespace "group-project": decision made by impersonation-proxy.concierge.pinniped.dev
```

There is a high chance that you are either in the wrong cluster or in the wrong
namespace.
Check if in the error message you can see the correct namespace.  If it is correct,
then check that you are part of the correct group.

If both are correct, you might be looking at the wrong cluster:
```bash
$ kubectl config get-contexts
CURRENT   NAME                 CLUSTER                     AUTHINFO                    NAMESPACE
          aws-apps-dev-1       aws-apps-dev-pinniped       aws-apps-dev-pinniped       advancetechie1-yokai
          aws-apps-prod-1      aws-apps-prod-pinniped      aws-apps-prod-pinniped
          aws-apps-staging-1   aws-apps-staging-pinniped   aws-apps-staging-pinniped
          aws-tools-prod-1     aws-tools-prod-pinniped     aws-tools-prod-pinniped
*         ovh-apps-dev-1       ovh-apps-dev-pinniped       ovh-apps-dev-pinniped       alpha-lima
          ovh-apps-prod-1      ovh-apps-prod-pinniped      ovh-apps-prod-pinniped
          ovh-apps-staging-1   ovh-apps-staging-pinniped   ovh-apps-staging-pinniped
          ovh-gpu-dev-1        ovh-gpu-dev-pinniped        ovh-gpu-dev-pinniped        ja-boundless
          ovh-tools-prod-1     ovh-tools-prod-pinniped     ovh-tools-prod-pinniped

```

You can see that my current context is `ovh-apps-dev-1` and the current namespace
is `alpha-lima`.


### Token Expired

This should not happen, since it will automatically refresh the token for you or open a browser window to login again.

If you get an error with token expired, please contact the Platform team.

### Check Your Groups

To verify what groups Okta is providing:

```bash
pinniped whoami --output json | jq '.status.kubernetesUserInfo.user.groups'
```

### Access Denied

If you receive "forbidden" errors:

1. Check your Okta group membership
2. Check you are in the correct cluster
3. Check you are in the correct namespace
4. Contact the Platform team for further assistance

### Browser Doesn't Open

If the browser doesn't open automatically:

```bash
# Copy the URL from the terminal and open it manually
pinniped get kubeconfig --upstream-identity-provider-type oidc 2>&1 | grep "https://"
```

## For Platform Engineers

### When to Update the Example Kubeconfig

The example kubeconfig should be updated when:

- **New cluster added** - A new Kubernetes cluster with Pinniped Concierge is deployed
- **Cluster removed** - A cluster is decommissioned
- **Certificate rotation** - Pinniped Concierge CA certificates are rotated
- **Supervisor changes** - The Pinniped Supervisor endpoint or configuration changes
- **Context naming changes** - Cluster context names are updated

### How to Update the Example Kubeconfig

To regenerate and update the example kubeconfig (requires admin access to clusters):

```bash
# 1. Regenerate the kubeconfig (outputs to kubeconfigs/pinniped-kubeconfig.example.yaml)
./scripts/generate-pinniped-kubeconfig.sh

# 2. Commit the changes
git add kubeconfigs/pinniped-kubeconfig.example.yaml
git commit -m "chore: update pinniped kubeconfig example"
git push
```

## Security Notes

- Tokens are cached locally and expire after the configured TTL
- Never share your kubeconfig file with others
- Report any suspicious access to the Security team
- Session recording is enabled for audit purposes

## Support

For access requests or issues:
- Contact the Platform team
