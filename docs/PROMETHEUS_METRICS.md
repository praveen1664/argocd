# Prometheus Metrics

[Prometheus](https://prometheus.io/docs/introduction/overview/) collects and stores metrics as time series data.

This short guide will not go further into what Prometheus is or its metrics format, and assumes you understand it. If
not, please read about it above.

## Prometheus Operator

In our clusters, we have deployed [Prometheus Operator](https://prometheus-operator.dev/). For a cluster "user", this
means that you do not have to manually configure Prometheus to scrape your metrics.

Instead, the operator provides two CRDs, the first being used way more commonly than the latter:
- ServiceMonitor
  ```yaml
  apiVersion: monitoring.coreos.com/v1
  kind: ServiceMonitor
  metadata:
    name: example-service
    labels:
      release: kube-prometheus-stack
  spec:
    selector:
      matchLabels:
        app.kubernetes.io/name: example
        app.kubernetes.io/instance: prod-example
    namespaceSelector:
      matchNames:
        - default
    endpoints:
      - port: metrics
        path: /metrics
        interval: 1m
  ```
- PodMonitor
  ```yaml
  apiVersion: monitoring.coreos.com/v1
  kind: PodMonitor
  metadata:
    name: example-pod
    labels:
      release: kube-prometheus-stack
  spec:
    selector:
      matchLabels:
        app.kubernetes.io/name: example
        app.kubernetes.io/instance: prod-example
    namespaceSelector:
      matchNames:
        - default
    podMetricsEndpoints:
      - port: metrics
        path: /metrics
        interval: 30s
  ```

> [!NOTE]
> In 99% of cases, you want a `ServiceMonitor`, not a `PodMonitor`. And in most cases, your Helm Chart will deploy it
> for you, see more bellow.

Deploy one of these, making sure the namespace selector and label selectors match your application's.

If successful, you should start seeing metrics in Grafana after a couple of minutes. You can search for your metrics
using Grafana's **Drilldown -> Metrics** feature. The following labels will also be automatically parsed and injected:
- app
- instance
- namespace
- container
- pod

Try to focus your dashboards and alarms on the first three.

## Helm Charts

If you are using a Helm Chart, it's extremely likely that the Helm chart supports deploying a Prometheus Operator
monitor for you.

For example, [generic-app](https://github.com/justadvancetechnology/helm-charts/blob/main/charts/generic-app/README.md#prometheus-metrics)
allows you to deploy a `ServiceMonitor` with as little as this:

```yaml
serviceMonitor:
  enabled: true
```

See your Chart's documentation, README and values.yaml file for more customization options.
