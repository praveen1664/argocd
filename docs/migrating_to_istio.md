# Kong/Nginx to Istio Migrations

We are migrating away from Ingress Controllers to using both the Gateway API and Istio for everything.

In this guide, we’ll share a few steps to help you perform a (theoretically) zero downtime migration.

## 1. Preparation

We assume that your application currently has an `Ingress` resource, either created manually or through a Helm Chart.
It probably looks like this:

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: some-app
  namespace: some-project
  annotations:
    cert-manager.io/cluster-issuer: letsencrypt-prod
    # Having your app proxied through Cloudflare makes this process a bit faster, but is not mandatory
    # More on this later
    external-dns.alpha.kubernetes.io/cloudflare-proxied: "true"
spec:
  ingressClassName: kong  # Could also be nginx
  rules:
  # Note that the subdomain MUST have exactly one level deep or be a subdomain of .aws.justadvancetechnology or .ovh.justadvancetechnology.
  # We won't support multi-level subdomains, as it creates a lot of issues.
  # Check the istio-ingress Gateway and ensure there is a wildcard match for your domain.
  - host: some-app-prod.justadvancetechnology.io
    http:
      paths:
      - backend:
          service:
            name: some-app
            port:
              number: 80
        path: /
        pathType: Prefix
  tls:
  - hosts:
    - some-app-prod.justadvancetechnology.io
    secretName: some-app-tls
```

The first step, is to create a `HTTPRoute` resource to match this. There are a few differences, however:

1. The object will point to Istio as its controller (duh, that’s our goal).
2. We will add an annotation to "disable" External DNS.
    1. We’ll use `external-dns.alpha.kubernetes.io/controller: "disabled"`. This will disable External DNS for this
     resource.
    2. Setting this annotation to anything other than `dns-controller` is enough to disable the integration, `disabled`
     is just more "clear".
3. TLS is handled at the Gateway, so we can omit it completely.

Your `HTTPRoute` object will look like this:

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: some-app
  namespace: some-project
  annotations:
    # Do not forget this annotation!
    external-dns.alpha.kubernetes.io/controller: "disabled"
spec:
  hostnames:
    - some-app-prod.justadvancetechnology.io
  parentRefs:
    - group: gateway.networking.k8s.io
      kind: Gateway
      name: gateway
      namespace: istio-ingress
  rules:
    - backendRefs:
        - group: ''
          kind: Service
          name: some-app
          port: 80
          weight: 1
      matches:
        - path:
            type: PathPrefix
            value: /
```

> [!NOTE]
> If you can create the `HTTPRoute` resource through the application’s Helm Chart, please do! It improves
> maintainability significantly, and you have way less bkiloplate to worry about. Charts like `generic-app` or
> `execution-beacon` support this.

The second step is to make sure that the namespace the application is enrolled on Istio’s ambient mode data plane.
This is done through these labels directly on the `Namespace` resource:

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: some-project
  labels:
    istio.io/dataplane-mode: ambient
    istio.io/use-waypoint: waypoint-gateway
    istio.io/use-waypoint-namespace: istio-ingress
```

Make sure both these changes are deployed and you are done with preparations! Don’t worry, you won’t see any changes to
live traffic yet.

> [!NOTE]
> You can validate that the new configuration is working by using `curl` with a `--connect-to` parameter. We "pretend"
> that the DNS has already been switched over (and ignore TLS errors). If our new load balancer is, for example,
> `k8s-istioing-gateway-abc123def456-abc123def456ghi789.elb.eu-west-1.amazonaws.com`, our `curl` might look like this:
> 
> ```bash
> curl -vk \ # We want to ignore TLS errors, so use -k
>   --connect-to 'some-app-prod.justadvancetechnology.io:443:k8s-istioing-gateway-abc123def456-abc123def456ghi789.elb.eu-west-1.amazonaws.com:443' \
>   https://some-app-prod.justadvancetechnology.io/
> ```
> 
> You can find Istio’s load balancer IP or domain by running `kubectl -n istio-ingress get service --field-selector=spec.type=LoadBalancer`
> and looking for the `gateway` address in the EXTERNAL-IP column.

## 2. Switching Over the Code

Switching over at this point is super easy. Make a pull requests with the following changes:

- On the `Ingress` resource, add the `external-dns.alpha.kubernetes.io/controller: "disabled"` annotation and remove the
  `external-dns.alpha.kubernetes.io/cloudflare-proxied` annotation if present.

```diff
 apiVersion: networking.k8s.io/v1
 kind: Ingress
 metadata:
   name: some-app
   namespace: some-project
   annotations:
     cert-manager.io/cluster-issuer: letsencrypt-prod
-    external-dns.alpha.kubernetes.io/cloudflare-proxied: "true"
+    external-dns.alpha.kubernetes.io/controller: "disabled"
```

- On the `HTTPRoute` resource, we’ll swap the annotation to `dns-controller`, which will enable the integration
  ([see here for the documentation](https://github.com/kubernetes-sigs/external-dns/blob/master/docs/annotations/annotations.md#external-dnsalphakubernetesiocontroller)).

```diff
 apiVersion: gateway.networking.k8s.io/v1
 kind: HTTPRoute
 metadata:
   name: some-app
   namespace: some-project
   annotations:
+    # Only add the cloudflare-proxied if it was present on the Ingress!
+    external-dns.alpha.kubernetes.io/cloudflare-proxied: "true"
-    external-dns.alpha.kubernetes.io/controller: "disabled"
+    external-dns.alpha.kubernetes.io/controller: "dns-controller"
```

## 3. Merging

Merge the pull request (after following normal PR guidelines!). The following should happen:

1. Within the next minute, External DNS will attempt to sync changes.
2. Since we added the `external-dns.alpha.kubernetes.io/controller: "disabled"` snippet to the `Ingress`, it will stop
  being considered as a source for hosts. The opposite happens for the `HTTPRoute`.
3. External DNS will update the DNS record for `some-app-prod.justadvancetechnology.io` from Kong’s or Nginx’s load balancer to
  Istio’s load balancer.
    1. If you don’t have Cloudflare Proxy configured, then this could take a minute. DNS propagation is generally fast,
      but servers and clients cache DNS entries. You should keep both the old and the new resources up for a least a day
      to ensure all clients have up-to-date data. Do not be fooled by looking at "0 traffic" for 30 minutes, some
      clients can cache DNS entries for days.
    2. If you are using Cloudflare Proxy, then the external DNS record does not change, only the internal CNAME used by
      Cloudflare. Usually this change takes less than a minute to propagate internally through Cloudflare.
4. Either way, monitor traffic from the old Ingress Controller and the new Istio setup to ensure a smooth transition.
  Only delete the old Ingress resource once you are sure all traffic has migrated.
    1. For Istio, you can use metrics such as `istio_requests_total`.
    2. For Kong, you can use `kong_http_requests_total`.

# Non HTTP Services

If you run into services that use the Ingress resource as just a means to have a DNS entry, the process is similar.
Instead of a HTTPRoute, you’ll instead have a TCPRoute or UDPRoute, like so:

```yaml
apiVersion: gateway.networking.k8s.io/v1alpha2
kind: TCPRoute
metadata:
  name: some-app
  annotations:
    # Use this annotation to inject the hostname after the switch!
    external-dns.alpha.kubernetes.io/hostname: "some-app-prod.justadvancetechnology.io"
spec:
  parentRefs:
    - group: gateway.networking.k8s.io
      kind: Gateway
      namespace: istio-ingress
      name: gateway
      sectionName: some-section-name  # You'll need a listener in the Istio Ingress application, and this sectionName becomes required

  rules:
    - backendRefs:
        - group: ""
          kind: Service
          name: some-app
          port: 1234
          weight: 1
```

The rest of the process is completely analogous:

- Create the *Route resource with the `external-dns.alpha.kubernetes.io/controller: "disabled"` annotation.
    - And a matching listener in istio-ingress.
- Once you are ready to switch:
    - Add the `external-dns.alpha.kubernetes.io/controller: "disabled"` to the old resource.
    - Add the `external-dns.alpha.kubernetes.io/hostname: "some-app-prod.justadvancetechnology.io"` to the new *Route resource.
    - Edit the `external-dns.alpha.kubernetes.io/controller` annotation in the *Route resource to be `"dns-controller"`
    - Merge the pull requests!
- Monitor application traffic and health.

You can verify the connection is working, prior to the switch, using `nc` or similar tooling, and by temporarily
modifying your `/etc/hosts` file so that the hostname points to the Istio LoadBalancer. Note that since we are not using
HTTP, your ability to validate this process might be limited.
