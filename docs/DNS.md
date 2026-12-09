# DNS Records

## Overview

DNS Records are managed by the [external-dns](https://github.com/kubernetes-sigs/external-dns) addon. It watches the Kubernetes API for `Ingress` and `HTTPRoute` resources and creates DNS records in CloudFlare.
SSL certificates are provisioned by [cert-manager](https://cert-manager.io/).

Considering the following HTTPRoute resource:

```yaml
---
apiVersion: gateway.networking.k8s.io/v1beta1
kind: HTTPRoute
metadata:
  name: example
  namespace: my-namespace
  annotations:
    external-dns.alpha.kubernetes.io/cloudflare-proxied: "true"
spec:
  parentRefs:
    - group: gateway.networking.k8s.io
      kind: Gateway
      name: gateway
      namespace: istio-ingress
  hostnames:
    - my-app.aws.dev-justadvancetechnology.xyz
  rules:
    - matches:
        - path:
            type: PathPrefix
            value: /
      backendRefs:
        - group: ""
          kind: Service
          name: my-service
          port: 8080
```

The record `my-app.aws.dev-justadvancetechnology.xyz` will be created automatically in CloudFlare. The SSL certificate will be automatically provisioned by cert-manager, issued by Let's Encrypt and validated by DNS-01 challenge.

## Domains Supported by Cluster

Each cluster supports specific domains based on the cloud provider and environment. Use the provider-specific subdomain (e.g., `*.aws.dev-justadvancetechnology.xyz` or `*.ovh.dev-justadvancetechnology.xyz`) to ensure proper routing.

### AWS Clusters

#### apps-dev-1

- `*.dev-justadvancetechnology.xyz`
- `*.aws.dev-justadvancetechnology.xyz` (recommended)
- `*.subdomain.dev-justadvancetechnology.xyz`

#### apps-staging-1

- `*.staging-justadvancetechnology.xyz`
- `*.aws.staging-justadvancetechnology.xyz` (recommended)

#### apps-prod-1

- `*.prod-justadvancetechnology.xyz`
- `*.aws.prod-justadvancetechnology.xyz` (recommended)
- `*.justadvancetechnology.io`
- `*.justadvancetechnology.dev`
- `*.ario-gateway.justadvancetechnology.dev`
- `*.buildernet.justadvancetechnology.dev`

#### tools-prod-1

- `*.prod-justadvancetechnology.xyz`
- `*.aws.prod-justadvancetechnology.xyz` (recommended)
- `*.justadvancetechnology.dev`

### OVH Clusters

#### apps-dev-1

- `*.dev-justadvancetechnology.xyz`
- `*.ovh.dev-justadvancetechnology.xyz` (recommended)

#### apps-staging-1

- `*.staging-justadvancetechnology.xyz`
- `*.ovh.staging-justadvancetechnology.xyz` (recommended)

#### apps-prod-1

- `*.prod-justadvancetechnology.xyz`
- `*.ovh.prod-justadvancetechnology.xyz` (recommended)
- `*.justadvancetechnology.io`
- `*.justadvancetechnology.dev`

#### tools-prod-1

- `*.prod-justadvancetechnology.xyz`
- `*.ovh.prod-justadvancetechnology.xyz` (recommended)
- `*.justadvancetechnology.dev`

#### gpu-dev-1

- `*.dev-justadvancetechnology.xyz`
- `*.ovh.dev-justadvancetechnology.xyz` (recommended)

> [!NOTE]
> `justadvancetechnology.dev` and `justadvancetechnology.io` are considered production domains.

> [!TIP]
> Use the provider-specific subdomains (e.g., `*.aws.dev-justadvancetechnology.xyz` or `*.ovh.dev-justadvancetechnology.xyz`) to clearly identify which cluster is serving the application.
