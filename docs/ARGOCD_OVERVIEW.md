# ArgoCD Overview

This repository contains the GitOps configuration for Just Advance Technology's Kubernetes infrastructure across AWS and OVH cloud providers.

## Repository Structure

The repository is organized by cloud provider and follows a hierarchical structure:

```txt
.
├── aws/
│   ├── clusters/           # Cluster-specific configurations
│   │   ├── apps-dev-1/     # Development cluster
│   │   ├── apps-staging-1/ # Staging cluster
│   │   ├── apps-prod-1/    # Production cluster
│   │   └── tools-prod-1/   # Tools cluster (ArgoCD, monitoring, etc.)
│   ├── projects/           # ArgoCD AppProjects and ApplicationSets
│   └── root/               # Root ArgoCD application (app-of-apps)
├── ovh/
│   ├── clusters/           # Same structure as AWS
│   │   ├── apps-dev-1/
│   │   ├── apps-staging-1/
│   │   ├── apps-prod-1/
│   │   ├── gpu-dev-1/      # GPU-enabled dev cluster (OVH only)
│   │   └── tools-prod-1/
│   ├── projects/
│   └── root/
├── admin/                  # Cluster-wide RBAC and Pinniped configuration
├── docs/                   # Documentation
├── kubeconfigs/            # Pinniped kubeconfig examples
└── scripts/                # Automation scripts
```

![Just Advance Technology Structure](./images/justadvancetechnology-structure.drawio.png)

## GitOps Workflow

All changes to the infrastructure are made through Git:

1. **Commit changes** to the `main` branch
2. **ArgoCD detects** the changes automatically
3. **ArgoCD applies** the changes to the target cluster
4. **Verify** the deployment via ArgoCD UI or kubectl

> [!IMPORTANT]
> Never apply changes directly via `kubectl apply`. All changes must go through Git to maintain consistency and auditability.

## ArgoCD Secrets

Secrets are managed through Infisical and synchronized to Kubernetes via the Infisical Secrets Operator. See [INFISICAL.md](./INFISICAL.md) for details.

![ArgoCD Secrets](./images/argocd-secrets.drawio.png)

## Related Documentation

- [ArgoCD Applications](./ARGOCD_APPLICATIONS.md) - How to create and manage applications
- [Infisical Secrets](./INFISICAL.md) - Secret management
- [DNS Records](./DNS.md) - Domain configuration
- [OAuth2 Proxy](./OAUTH2_PROXY.md) - Authentication for web applications
- [Pinniped](./PINNIPED.md) - Kubernetes authentication via Okta
- [Image Updater](./IMAGE_UPDATER.md) - Automatic image updates
