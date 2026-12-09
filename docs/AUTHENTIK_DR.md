# Authentik Disaster Recovery Runbook

## Scope

One failure mode is currently covered:

- **Case A** — `aws-tools-prod-1` cluster outage with RDS still reachable. Manual DNS swap on Cloudflare.

> RDS-loss DR (previously "Case B" with cnpg promotion) has been rolled back. The cnpg passive on `ovh-tools-prod-1` is removed; cross-region protection will be revisited as an RDS-native cross-region read replica. Until that lands, RDS instance loss is unrecovered.

> Auto-failover via Cloudflare Load Balancing is tracked as a follow-up — current Cloudflare plan is Pro and does not include native LB.

## Architecture summary

- **Active**: Authentik on `aws-tools-prod-1` exposed at `authentik.justadvancetechnology.dev` (Cloudflare-proxied), connected to RDS PostgreSQL in `eu-west-1`.
- **Passive**: Authentik on `ovh-tools-prod-1` exposed at `authentik-ovh.justadvancetechnology.dev` (Cloudflare-proxied), connected to the same RDS in normal operation. server replicas=2, worker replicas=2.

## Pre-conditions

- OVH passive Authentik is healthy and reaches RDS.

## Case A — AWS cluster outage, RDS still reachable

OVH passive Authentik already has the same DB connection. Failover = Cloudflare DNS swap.

### A.1. Verify OVH side is healthy

```bash
kubectl get pods --context ovh-tools-prod-1 -n authentik
curl -sS -o /dev/null -w '%{http_code}\n' https://authentik-ovh.justadvancetechnology.dev/-/health/ready/
```

Expect: server pods Ready, HTTP 200.

### A.2. Swap the Cloudflare DNS record

`authentik.justadvancetechnology.dev` is created by external-dns from the `authentik-server` HTTPRoute on AWS. To force the public hostname onto OVH:

Option 1 (preferred — Cloudflare console, no repo change):

1. Cloudflare → `justadvancetechnology.dev` → DNS records.
2. Find the `authentik` record (CNAME or A pointing at the AWS gateway).
3. Edit the value to point at the OVH gateway IP/CNAME (look up `authentik-ovh.justadvancetechnology.dev`'s current target).
4. TTL: 60s. Proxy: on.

Option 2 (repo-driven):

1. In the AWS values file, change the route hostname from `authentik.justadvancetechnology.dev` to a stub like `authentik-aws-down.justadvancetechnology.dev` and merge — external-dns deletes the AWS record.
2. In the OVH values file, change the route hostname from `authentik-ovh.justadvancetechnology.dev` to `authentik.justadvancetechnology.dev` and merge — external-dns recreates the record pointing at OVH.

Option 1 is faster for an outage. Option 2 is the desired permanent state if the cluster is unrecoverable.

### A.3. Verify

```bash
dig +short authentik.justadvancetechnology.dev
curl -sS -o /dev/null -w '%{http_code}\n' https://authentik.justadvancetechnology.dev/-/health/ready/
```

Browser test: log in via https://authentik.justadvancetechnology.dev.

### A.4. Recovery (AWS comes back)

Restore the original DNS target (Option 1) or revert the values changes (Option 2). External-dns reconciles.

## Case B — RDS unavailable

**Not currently covered.** The cnpg-based passive previously documented here was rolled back (logical replication was broken since 2026-05-06 — `_ha_smoke_test` table missing on cnpg pinned the RDS replication slot at ~100GB retained WAL). Replacement plan is a cross-region RDS read replica; until it lands, RDS instance loss is unrecovered.

## Outstanding RDS cleanup (one-time)

The orphaned logical replication slot `authentik_sub` and publication `authentik_pub` were intentionally left on RDS to avoid touching production during the cnpg rollback. RDS continues to retain WAL until the slot is dropped — monitor `FreeStorageSpace` and clean up on the next maintenance window:

```sql
-- on RDS as the master user
SELECT pg_drop_replication_slot('authentik_sub');
DROP PUBLICATION authentik_pub;
```

After dropping, RDS releases retained WAL on the next checkpoint.

## Rehearsal

- Tabletop: quarterly.
- Live rehearsal: yearly, in a stage environment.
