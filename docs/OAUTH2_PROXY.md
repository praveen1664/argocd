# OAuth2 Proxy Authentication with Okta

This guide explains how to add OAuth2 authentication via Okta to your application using the centralized oauth2-proxy deployment.

## Overview

The OAuth2 proxy provides a centralized authentication layer for internal applications. It uses:

- **OAuth2-proxy**: Handles OIDC authentication with Okta
- **Nginx router**: Routes authenticated requests to upstream services and performs group-based authorization

### Architecture

```
┌─────────────┐     ┌─────────────────┐     ┌─────────────────┐     ┌─────────────────┐
│   Browser   │────▶│  Istio Gateway  │────▶│  OAuth2-Proxy   │────▶│  Nginx Router   │────▶ Your App
└─────────────┘     └─────────────────┘     └─────────────────┘     └─────────────────┘
                                                    │
                                                    ▼
                                            ┌─────────────┐
                                            │    Okta     │
                                            └─────────────┘
```

**Flow:**
1. User accesses your application's URL
2. HTTPRoute directs traffic to oauth2-proxy
3. OAuth2-proxy redirects to Okta for authentication (if not authenticated)
4. After authentication, oauth2-proxy forwards the request to the nginx router
5. Nginx router validates group membership and proxies to your application

## Prerequisites

- Your application is deployed in the cluster with a Kubernetes Service
- You know which Okta group(s) should have access to your application
- You have access to modify the oauth2-proxy nginx configuration

## Step-by-Step Integration Guide

### Step 1: Identify Your Cluster's Domain

Each cluster has a specific domain suffix. Use the appropriate one for your deployment:

| Cloud | Environment | Domain Suffix |
|-------|-------------|---------------|
| AWS | dev | `.aws.dev-justadvancetechnology.xyz` |
| AWS | staging | `.aws.staging-justadvancetechnology.xyz` |
| AWS | prod | `.aws.prod-justadvancetechnology.xyz` |
| OVH | dev | `.ovh.dev-justadvancetechnology.xyz` |
| OVH | staging | `.ovh.staging-justadvancetechnology.xyz` |
| OVH | prod | `.ovh.prod-justadvancetechnology.xyz` |

### Step 2: Modify the Nginx Router Configuration

Edit the `values.nginx.yaml` file for your cluster:

```
<cloud>/clusters/<cluster-name>/ja-platform/oauth2-proxy/values.nginx.yaml
```

You need to make **three changes** to the `serverBlock` section:

#### 2.1 Add an Upstream Definition

Add your application's service as an upstream at the top of the `serverBlock`:

```nginx
upstream my-app {
  server my-app-service.my-namespace.svc.cluster.local:8080;
}
```

**Format:** `<service-name>.<namespace>.svc.cluster.local:<port>`

#### 2.2 Add Host-to-Upstream Mapping

Add an entry to the `$upstream_name` map:

```nginx
map $http_x_forwarded_host $upstream_name {
    "my-app.aws.dev-justadvancetechnology.xyz"   "my-app";
    # ... existing entries ...
    default                            "";
}
```

#### 2.3 Add Authorization Rules

Add authorization rules to the `$auth_result` map:

```nginx
map "$http_x_forwarded_host:$http_x_forwarded_groups" $auth_result {
    default                                                    "deny";
    "~my-app.aws.dev-justadvancetechnology.xyz:.*role_ja_devops.*"    "allow";
    "~my-app.aws.dev-justadvancetechnology.xyz:.*role_my_team.*"          "allow";
    # ... existing entries ...
}
```

**Important notes:**
- The `~` prefix enables regex matching
- Use `.*` before and after the group name because `$http_x_forwarded_groups` contains a comma-separated list
- You can add multiple rules for the same host to allow different groups
- Group names come from Okta and are typically prefixed with `role_`

#### Complete Example

Here's a complete example adding `goldilocks` application:

```nginx
serverBlock: |-
  # Upstream definitions
  upstream prometheus {
    server kube-prometheus-stack-prometheus.monitoring.svc.cluster.local:9090;
  }

  upstream goldilocks {
    server goldilocks-dashboard.goldilocks.svc.cluster.local:80;
  }

  # Map host to upstream name
  map $http_x_forwarded_host $upstream_name {
    "prometheus.aws.dev-justadvancetechnology.xyz"   "prometheus";
    "goldilocks.aws.dev-justadvancetechnology.xyz"   "goldilocks";
    default                               "";
  }

  # Authorization: check host + groups combination
  map "$http_x_forwarded_host:$http_x_forwarded_groups" $auth_result {
    default                                                        "deny";
    "~prometheus.aws.dev-justadvancetechnology.xyz:.*role_ja_devops.*"    "allow";
    "~goldilocks.aws.dev-justadvancetechnology.xyz:.*role_ja_bros.*"      "allow";
  }

  server {
    # ... server configuration (don't modify) ...
  }
```

### Step 3: Create an HTTPRoute for Your Application

Create an HTTPRoute that routes traffic to the oauth2-proxy service:

```yaml
---
apiVersion: gateway.networking.k8s.io/v1beta1
kind: HTTPRoute
metadata:
  name: my-app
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
          name: oauth2-proxy
          namespace: oauth2-proxy
          port: 80
          weight: 1
      filters:
        - type: RequestHeaderModifier
          requestHeaderModifier:
            set:
              - name: x-forwarded-proto
                value: https
              - name: x-forwarded-host
                value: my-app.aws.dev-justadvancetechnology.xyz
              - name: X-Auth-Request-Redirect
                value: https://my-app.aws.dev-justadvancetechnology.xyz/
```

**Critical Headers:**
- `x-forwarded-host`: MUST match the hostname exactly - this is how the nginx router identifies which upstream to use
- `X-Auth-Request-Redirect`: MUST be set to the full URL (with `https://` prefix and trailing `/`) - this tells oauth2-proxy where to redirect after successful Okta authentication. Without this header, users will be redirected to the oauth2-proxy domain instead of your application.

### Step 4: Update the ReferenceGrant

Since your HTTPRoute is in a different namespace than `oauth2-proxy`, you need to update the ReferenceGrant to allow cross-namespace references.

Each cluster already has a ReferenceGrant configured at:

```
<cloud>/clusters/<cluster-name>/ja-platform/oauth2-proxy/reference-grant.yaml
```

Add your namespace to the `from` section of the existing ReferenceGrant:

```yaml
---
apiVersion: gateway.networking.k8s.io/v1beta1
kind: ReferenceGrant
metadata:
  name: oauth2-proxy
  namespace: oauth2-proxy
spec:
  from:
  - group: gateway.networking.k8s.io
    kind: HTTPRoute
    namespace: monitoring
  - group: gateway.networking.k8s.io
    kind: HTTPRoute
    namespace: my-namespace  # Add your namespace here
  to:
  - group: ""
    kind: Service
    name: oauth2-proxy
```

### Step 5: Commit and Deploy

1. Commit your changes to the `main` branch
2. ArgoCD will automatically detect and apply the changes
3. Test access to your application URL

## Debugging

### Common Issues

| Issue | Cause | Solution |
|-------|-------|----------|
| 403 Forbidden | Missing group membership | Verify user is in the correct Okta group and the group name matches in nginx config |
| 404 Not Found | Upstream not configured | Check that the hostname is mapped in `$upstream_name` |
| Redirect loop | Missing `x-forwarded-proto` header | Ensure the HTTPRoute sets `x-forwarded-proto: https` |
| Connection refused | Wrong service address | Verify the upstream service address and port are correct |
| Redirected to oauth2 domain after login | Missing `X-Auth-Request-Redirect` header | Add the `X-Auth-Request-Redirect` header with the full URL to your HTTPRoute |
| Shows "OK" after Okta login | Missing `X-Auth-Request-Redirect` header | The nginx router returns "OK" for unmapped hosts; add the redirect header to your HTTPRoute |

### Verifying Configuration

1. **Check if your upstream is reachable from within the cluster:**
   ```bash
   kubectl run -it --rm debug --image=curlimages/curl --restart=Never -- \
     curl http://my-app-service.my-namespace.svc.cluster.local:8080/health
   ```

2. **Check oauth2-proxy logs:**
   ```bash
   kubectl logs -n oauth2-proxy -l app.kubernetes.io/name=oauth2-proxy
   ```

3. **Check nginx router logs:**
   ```bash
   kubectl logs -n oauth2-proxy -l app.kubernetes.io/name=nginx
   ```

## Security Considerations

- All traffic goes through Okta authentication before reaching your application
- Group-based authorization is enforced at the nginx router level
- Cookies are scoped to the domain suffix (e.g., `.aws.dev-justadvancetechnology.xyz`)
- TLS termination happens at the Istio Gateway

## Examples

### Real-World Example: Prometheus

The Prometheus monitoring UI is protected via oauth2-proxy:

- **Nginx upstream:**
  ```nginx
  upstream prometheus {
    server kube-prometheus-stack-prometheus.monitoring.svc.cluster.local:9090;
  }
  ```

- **Host mapping:**
  ```nginx
  "prometheus.ovh.dev-justadvancetechnology.xyz"   "prometheus";
  ```

- **Authorization:**
  ```nginx
  "~prometheus.ovh.dev-justadvancetechnology.xyz:.*role_ja_devops.*"    "allow";
  ```

- **HTTPRoute:** `ovh/clusters/apps-dev-1/ja-platform/kube-prometheus-stack/ingress/httproute-prometheus.yaml`

## Related Documentation

- [Infisical Secrets Management](INFISICAL.md) - How to manage secrets including OAuth credentials
- [ArgoCD Applications](ARGOCD_APPLICATIONS.md) - How applications are deployed
