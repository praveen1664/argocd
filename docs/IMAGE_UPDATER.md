# ArgoCD Image Updater

## Overview

ArgoCD Image Updater is a powerful tool that automatically updates container images of Kubernetes applications managed by ArgoCD. It enhances GitOps workflows by automating the process of updating image versions without manual intervention.

### What is ArgoCD Image Updater?

ArgoCD Image Updater is an add-on component for ArgoCD that:

- Monitors container image registries for new versions
- Automatically updates application manifests with the latest allowed image versions
- Works with applications that are managed by ArgoCD
- Supports both Helm charts and Kustomize applications

### How it Works

1. **Polling**: ArgoCD Image Updater periodically checks ArgoCD applications for configured images to update
2. **Registry Check**: It queries container registries for newer versions of the images
3. **Update Application**: When a new version is found, it updates the application to use the new version
4. **Synchronization**: ArgoCD detects the changes and deploys the updated version to your cluster

The update process follows these steps:

1. Image Updater scans for applications with appropriate annotations
2. For each image specified in the annotations, it checks if there's a newer version according to the defined update strategy
3. If a newer version is available that matches the constraints, it updates the application configuration
4. Depending on your ArgoCD sync policy, the application is either automatically updated or marked as out-of-sync

## Configuring Your Applications

To enable automatic image updates for your applications, you need to add specific annotations to your ArgoCD Application resources.

### Basic Configuration

At minimum, you need to specify which images should be updated:

```yaml
apiVersion: argoproj.io/v1alpha1
kind: Application
metadata:
  name: my-application
  annotations:
    argocd-image-updater.argoproj.io/image-list: myapp=myregistry/myapp:1.0.0
    argocd-image-updater.argoproj.io/myapp.update-strategy: semver
    argocd-image-updater.argoproj.io/write-back-method: git
```

### Update Strategies

ArgoCD Image Updater supports several update strategies:

1. **semver** (default): Updates to the highest allowed semantic version
2. **newest-build** (previously "latest"): Updates to the most recently created image tag
3. **alphabetical** (previously "name"): Updates to the last tag in alphabetically sorted list
4. **digest**: Updates to the most recent pushed version of a mutable tag. This is useful in case you want to use the "latest" tag.

Configure the update strategy for an image:

```yaml
argocd-image-updater.argoproj.io/update-strategy: semver
```

### Version Constraints

You can restrict updates to specific version ranges:

```yaml
# Only update within 1.x.x versions
argocd-image-updater.argoproj.io/image-list: myapp=myregistry/myapp:~1
```

### Filtering Tags

Control which tags are considered for updates:

```yaml
# Only consider tags matching the regular expression
argocd-image-updater.argoproj.io/myapp.allow-tags: regexp:^release-.*$

# Ignore specific tags
argocd-image-updater.argoproj.io/myapp.ignore-tags: latest, master, develop
```

### Multi-architecture Images

If you're working with multi-architecture images or clusters, specify the allowed platforms:

```yaml
argocd-image-updater.argoproj.io/myapp.platforms: linux/amd64,linux/arm64
```

### Write-back Methods

ArgoCD Image Updater can update applications in two ways:

1. **argocd**: Uses the ArgoCD API to set parameters (imperative mode)
2. **git**: Commits changes back to your Git repository (declarative mode)

Configure the write-back method:

```yaml
argocd-image-updater.argoproj.io/write-back-method: git
```

### Helm Applications

For Helm applications, you can specify which parameters should be updated:

```yaml
argocd-image-updater.argoproj.io/image-list: frontend=myregistry/frontend,backend=myregistry/backend
argocd-image-updater.argoproj.io/frontend.helm.image-name: frontend.image.repository
argocd-image-updater.argoproj.io/frontend.helm.image-tag: frontend.image.tag
argocd-image-updater.argoproj.io/backend.helm.image-name: backend.image.repository
argocd-image-updater.argoproj.io/backend.helm.image-tag: backend.image.tag
```

### Kustomize Applications

For Kustomize applications, specify the original image name if different:

```yaml
argocd-image-updater.argoproj.io/image-list: myalias=myregistry/myapp
argocd-image-updater.argoproj.io/myalias.kustomize.image-name: originalorg/originalimage
```

## Real-world Examples

### Example 1: Updating to Latest Patch Version

To keep an application updated to the latest patch version within a specific minor release:

```yaml
argocd-image-updater.argoproj.io/image-list: myapp=myregistry/myapp:~1.2
```

### Example 2: Multiple Images in a Helm Chart

To update multiple images in the same Helm chart:

```yaml
argocd-image-updater.argoproj.io/image-list: backend=myregistry/backend,frontend=myregistry/frontend
argocd-image-updater.argoproj.io/backend.helm.image-name: backend.image.repository
argocd-image-updater.argoproj.io/backend.helm.image-tag: backend.image.tag
argocd-image-updater.argoproj.io/frontend.helm.image-name: frontend.image.repository
argocd-image-updater.argoproj.io/frontend.helm.image-tag: frontend.image.tag
```

### Example 3: Tracking Latest Builds

To always update to the most recently built image:

```yaml
argocd-image-updater.argoproj.io/image-list: myapp=myregistry/myapp
argocd-image-updater.argoproj.io/myapp.update-strategy: newest-build
argocd-image-updater.argoproj.io/myapp.allow-tags: regexp:^v[0-9]+\.[0-9]+\.[0-9]+-[0-9a-f]+$
```

### Example from Just Advance Technology Repository

Here's an example of how ArgoCD Image Updater is configured in the Just Advance Technology repository:

```yaml
metadata:
  annotations:
    argocd-image-updater.argoproj.io/image-list: "backend=justadvancetechnology.jfrog.io/<group>-oci-local-dev/myapp-backend:latest,frontend=justadvancetechnology.jfrog.io/<group>-oci-local-dev/myapp-frontend:latest"
    argocd-image-updater.argoproj.io/backend.platforms: linux/arm64
    argocd-image-updater.argoproj.io/frontend.platforms: linux/arm64
    argocd-image-updater.argoproj.io/update-strategy: digest
    argocd-image-updater.argoproj.io/write-back-method: git
```

## Limitations

- Only works with applications managed by ArgoCD
- Only supports applications rendered with Helm or Kustomize
- Templates must support specifying image tags via parameters
- Image pull secrets must exist in the same cluster as ArgoCD Image Updater

## Additional Resources

- [ArgoCD Image Updater Documentation](https://argocd-image-updater.readthedocs.io/)
- [GitHub Repository](https://github.com/argoproj-labs/argocd-image-updater)
- [CNCF Slack: #argo-cd-image-updater](https://slack.cncf.io/)
