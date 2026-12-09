# OCI Proxy Registries

Most public OCI registries are proxied through Artifactory at `justadvancetechnology.jfrog.io`.
If you spot a registry that is not proxied, consider adding it! [Proxy registries are managed here](
https://github.com/justadvancetechnology/terragrunt/blob/main/config/project_ja.yaml#L222).

To use a proxied image, replace the original registry hostname with the corresponding proxy URL below.

## Registry Map

| Registry                      | Original URL            | Proxy URL                                          |
|-------------------------------|-------------------------|----------------------------------------------------|
| Docker Hub                    | `registry-1.docker.io`  | `justadvancetechnology.jfrog.io/ja-oci-remote-dockerhub`  |
| GitHub Container Registry     | `ghcr.io`               | `justadvancetechnology.jfrog.io/ja-oci-remote-ghcr`       |
| Quay.io                       | `quay.io`               | `justadvancetechnology.jfrog.io/ja-oci-remote-quay`       |
| Google Container Registry     | `gcr.io`                | `justadvancetechnology.jfrog.io/ja-oci-remote-gcr`        |
| Google Artifact Registry (US) | `us-docker.pkg.dev`     | `justadvancetechnology.jfrog.io/ja-oci-remote-us-pkgdev`  |
| Google Artifact Registry (us-east1) | `us-east1-docker.pkg.dev` | `justadvancetechnology.jfrog.io/ja-oci-remote-us-east1-pkgdev` |
| Google Artifact Registry (EU) | `europe-docker.pkg.dev` | `justadvancetechnology.jfrog.io/ja-oci-remote-eu-pkgdev`  |
| Kubernetes Registry           | `registry.k8s.io`       | `justadvancetechnology.jfrog.io/ja-oci-remote-k8s`        |
| Amazon ECR Public             | `public.ecr.aws`        | `justadvancetechnology.jfrog.io/ja-oci-remote-ecr-public` |
| NVIDIA NGC                    | `nvcr.io`               | `justadvancetechnology.jfrog.io/ja-oci-remote-nvcr`       |
| Suse Registry                 | `registry.suse.com`     | `justadvancetechnology.jfrog.io/ja-oci-remote-suse`       |

The Pod must have the JFrog Artifactory image pull credentials configured!

## Usage

Replace the registry hostname with the proxy URL, keeping the rest of the image path intact:

```
<registry-hostname>/<namespace>/<image>:<tag>

justadvancetechnology.jfrog.io/ja-oci-remote-<suffix>/<namespace>/<image>:<tag>
```

## Examples

**Docker Hub** (note: the registry hostname is often omitted):
```shell
# Before, explicit registry
docker.io/nginx:alpine

# Before, omitted (shorthand, same image)
nginx:alpine

# After
justadvancetechnology.jfrog.io/ja-oci-remote-dockerhub/nginx:alpine
```

**GitHub Container Registry:**
```shell
# Before
ghcr.io/some-namespace/some-image:tag

# After
justadvancetechnology.jfrog.io/ja-oci-remote-ghcr/some-namespace/some-image:tag
```
