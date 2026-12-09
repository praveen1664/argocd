# Infisical

Open Source Secret Management

Infisical organizes secrets into **Projects**, which are essentially Just Advance Technology departments.
For example, there is an 'Ja', 'Core', 'Bravo', etc.

Inside the project environment, the following structure is used:

```txt
├── apps/
│   └── accelerated-hiring/  (Application Name)
│       ├── dagster/  (Sub folder of project secrets, ie 'api-keys', 'auth')
│       ├── vpn/
│       ├── auth/
│       │   ├── OKTA_OAUTH2_PROXY_CLIENT_ID
│       │   └── OKTA_OAUTH2_PROXY_SECRET_KEY
│       └ ANTHROPIC_API_KEY   (Secret in the project root)
├── aws/  (AWS Secrets if using AWS services)
│   └── accelerated-hiring/  (Application Name)
│       └── eu-west-1/  (Region code that AWS services are deployed to)
│           └── justadvancetechnology-hiring/  (RDS database name)
│               ├── DB_PASSWORD  (Secrets populated by terragrunt)
│               ├── DB_HOST
│               ├── DB_USERNAME
│               └── DB_PORT
├── artifactory/  (Artifactory Secrets for Jfrog container registry)
```

Secrets in the `aws` folders will be populated by terragrunt.
Application specific secrets like API keys, auth tokens, etc should be added to the `apps` folder under the project name.

![Infisical Secrets](images/infisical-secret-overview-dashboard.png)

Infisical has 3 environments: dev, staging, and prod, and secrets will be set for each environment.

## Overview

Infisical Secrets can be fetched from K8s by using the Infisical Secrets Operator. The authentication method differs between AWS and OVH clusters.

### AWS Clusters (IAM Authentication)

For AWS clusters, use AWS IAM authentication:

```yaml
---
apiVersion: secrets.infisical.com/v1alpha1
kind: InfisicalSecret
metadata:
  name: <secret-name>
  namespace: <secret-namespace>
spec:
  authentication:
    awsIamAuth:
      identityId: <Depends on the environment, see Identities section below>
      secretsScope:
        projectSlug: <project-slug>
        envSlug: dev|staging|prod
        secretsPath: "/apps/<project>/<app>/"
        recursive: false
  managedKubeSecretReferences:
    - secretName: <secret-name>
      secretNamespace: <secret-namespace>
      creationPolicy: Owner
      secretType: Opaque
  resyncInterval: 60
```

### OVH Clusters (Universal Authentication)

For OVH clusters, use Universal Authentication with a shared credential:

```yaml
---
apiVersion: secrets.infisical.com/v1alpha1
kind: InfisicalSecret
metadata:
  name: <secret-name>
  namespace: <secret-namespace>
spec:
  authentication:
    universalAuth:
      credentialsRef:
        secretName: universal-auth-credentials
        secretNamespace: infisical
      secretsScope:
        projectSlug: <project-slug>
        envSlug: dev|staging|prod
        secretsPath: "/apps/<project>/<app>/"
        recursive: false
  managedKubeSecretReferences:
    - secretName: <secret-name>
      secretNamespace: <secret-namespace>
      creationPolicy: Owner
      secretType: Opaque
  resyncInterval: 60
```

> [!NOTE]
> The `universal-auth-credentials` secret is pre-configured in the `infisical` namespace on all OVH clusters.

### Mapping fields

Assuming you have mixed secrets in the Infisical, you can use the `template` field to map them to the Kubernetes secret. In the example below, we have a secret called `token` in Infisical.

```yaml
---
apiVersion: secrets.infisical.com/v1alpha1
kind: InfisicalSecret
...
spec:
  managedKubeSecretReferences:
    - secretName: <secret-name>
      secretNamespace: <secret-namespace>
      creationPolicy: Owner
      secretType: Opaque
      template:
        includeAllSecrets: false
        data:
          token: "{{ .token.Value }}"
          api_key: "{{ .different_name.Value }}"
          hardcoded_secret: "123456"
```

## Identities

### AWS Clusters

Each environment uses a different identity to access the secrets.

| Environment | IdentityId                             |
|-------------|----------------------------------------|
| dev         | `47f1be64-7f5d-4360-bbaf-2ffbbfe2ac78` |
| staging     | `2ee5b5fb-fcb6-4b41-a97d-8e63f62ea506` |
| prod        | `bba27dda-14f8-4287-a5e4-8179b21e6553` |

### OVH Clusters

OVH clusters use Universal Authentication. The credentials are stored in a shared secret in the `infisical` namespace. No identity ID is required.

| Environment | Authentication Method |
|-------------|----------------------|
| dev         | `universalAuth` via `infisical/universal-auth-credentials` |
| staging     | `universalAuth` via `infisical/universal-auth-credentials` |
| prod        | `universalAuth` via `infisical/universal-auth-credentials` |

## Environment Slug Mapping

| Cluster         | envSlug   |
|-----------------|-----------|
| apps-dev-1      | `dev`     |
| gpu-dev-1       | `dev`     |
| apps-staging-1  | `staging` |
| apps-prod-1     | `prod`    |
| tools-prod-1    | `prod`    |
