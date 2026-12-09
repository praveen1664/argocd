# Applications

## Overview

This section gives an overview of the structure of the ArgoCD and applications configuration in this repository. The [Getting Started](#getting-started) section provides guidance on how to do the initial ArgoCD config and add new applications.

### ArgoCD Configuration

ArgoCD configuration resides in the `<provider>/projects` directory. The configuration follow the naming convention `<group>-<project-name>`, where `<group>` is the name of the group that owns the project and `<project-name>` is the name of the project belonging to the group.

Naming examples:

- ja-platform, where `ja` is the group and `platform` is the project name.
- alpha-sierra, where `alpha` is the group and `sierra` is the project name.

Folder structure:

```txt
projects
├── ja-platform
│   ├── application-set.yaml
│   └── app-project.yaml
└── alpha-sierra
    ├── application-set.yaml
    └── app-project.yaml
```

> [!IMPORTANT]
> The project name is NOT the application name, it's the Just Advance Technology project name.

### Applications Configuration

Each project can have multiple applications. The configuration for each application is stored in the `<provider>/clusters/<cluster_name>/<group>-<project-name>/<app name>` directory.

Folder structure:

```txt
clusters/apps-dev-1/
├── ja-platform
└── alpha-sierra
    ├── namespaces-config
    │   └── namespace.yaml
    ├── app1
    │   ├── certificate.yaml
    │   ├── infisical-secret.yaml
    │   ├── kustomization.yaml
    │   └── values.yaml
    └── app2
        ├── kustomization.yaml
        └── values.yaml
```

## Getting Started

When adding applications for a new project, you need to do the initial ArgoCD configuration and then add the application configuration.

### Initial ArgoCD Configuration

To automatically create the ArgoCD configuration, use the [Ja Platform ArgoCD Init](https://ja-platform.aws.prod-justadvancetechnology.xyz/argocd/init) tool.

### Adding a New Application

Once the ArgoCD configuration is in place, applications are automatically onboarded once you add them to the correct directory in the GitOps repository, as described above, on the [Applications Configuration](#applications-configuration) section.

> [!NOTE]
> The namespace configuration is automatically created by the [Ja Platform ArgoCD Init](https://ja-platform.aws.prod-justadvancetechnology.xyz/argocd/init) tool during the initial setup.

1. Create a new directory for the application in the `<provider>/clusters/<cluster_name>/<group>-<project-name>` directory.
2. Add the application configuration files (e.g., `kustomization.yaml`, `values.yaml`).
