# TeslaMate Helm Chart

[TeslaMate](https://docs.teslamate.org) is a self-hosted data logger for your Tesla. This chart installs it on Kubernetes, together with these components:

| Component | Purpose | Installed by default | Use your own instead |
| --- | --- | --- | --- |
| TeslaMate | Records the data and provides the web interface | Yes | |
| PostgreSQL | Stores the data | Yes | [Existing PostgreSQL server](#using-an-existing-postgresql-server) |
| Mosquitto | Publishes the car's state over MQTT | Yes | [Existing MQTT broker](#using-an-existing-mqtt-broker) |
| Grafana | Shows the dashboards | Yes | [Existing Grafana](#using-an-existing-grafana) |
| [TeslaMateApi](https://github.com/tobiasehlert/teslamateapi) | REST API for the data | No | |

## Contents

- [Prerequisites](#prerequisites)
- [Installing](#installing)
- [Upgrading](#upgrading)
- [Uninstalling](#uninstalling)
- [Configuration](#configuration)
  - [Credentials](#credentials)
  - [Exposing the web interfaces](#exposing-the-web-interfaces)
  - [Using an existing PostgreSQL server](#using-an-existing-postgresql-server)
  - [Using an existing MQTT broker](#using-an-existing-mqtt-broker)
  - [Using an existing Grafana](#using-an-existing-grafana)
  - [TeslaMateApi](#teslamateapi)
  - [Storage](#storage)
  - [Network policies](#network-policies)
  - [TeslaMate settings](#teslamate-settings)
- [Parameters](#parameters)

## Prerequisites

- Kubernetes 1.25+
- Helm 3.8+
- A StorageClass, unless you bring your own volumes
- Optional: the Gateway API or an ingress controller, the External Secrets Operator

## Installing

The chart needs an encryption key and passwords. It does not generate them for you.

```yaml
# values.yaml
encryption:
  key: "<long random string>" # e.g. from: openssl rand -base64 48
database:
  credentials:
    password: "<password>"
mqtt:
  credentials:
    password: "<password>"
grafana:
  admin:
    password: "<password>"
```

```bash
helm install teslamate oci://ghcr.io/dannyyy/charts/teslamate \
  --namespace teslamate --create-namespace \
  --values values.yaml
```

Keep the encryption key safe. It protects your Tesla API tokens, and if it changes, you have to sign in to Tesla again.

## Upgrading

```bash
helm upgrade teslamate oci://ghcr.io/dannyyy/charts/teslamate \
  --namespace teslamate --values values.yaml
```

Back up your database first: a new TeslaMate version may change its structure, and there is no way back without a backup. See [Backup and restore](https://docs.teslamate.org/docs/maintenance/backup_restore) in the TeslaMate documentation.

## Uninstalling

```bash
helm uninstall teslamate --namespace teslamate
```

The volumes of PostgreSQL and Grafana are kept. Delete their PersistentVolumeClaims yourself if you no longer need the data.

## Configuration

### Credentials

Passwords, tokens and the encryption key can come from three sources. Choose one for each block:

**Plain values**

```yaml
database:
  credentials:
    username: teslamate
    password: my-password
```

**An existing Secret**

```yaml
database:
  credentials:
    existingSecret: my-secret
    secretKeys:
      username: username # leave empty to use database.credentials.username
      password: password
```

**An `ExternalSecret`**, created by the chart for the External Secrets Operator

```yaml
externalSecrets:
  secretStoreRef:
    name: my-store
    kind: ClusterSecretStore

database:
  credentials:
    username: teslamate
    externalSecret:
      enabled: true
      data:
        password:
          key: teslamate
          property: database_password
```

This works for all of these blocks:

| Block | Fields | Required |
| --- | --- | --- |
| `encryption` | `key` | Always |
| `database.credentials` | `username`, `password` | Always |
| `mqtt.credentials` | `username`, `password` | Unless `mqtt.auth` or `mqtt.enabled` is `false` |
| `grafana.admin` | `username`, `password` | If Grafana is installed |
| `grafana.databaseCredentials` | `username`, `password` | Optional: a separate database user for Grafana |
| `teslamateApi.auth` | `token` | If API commands are enabled |

Good to know:

- PostgreSQL and Grafana only read their passwords on the first start. To change one later, change it in the application as well.
- After changing an existing Secret or `ExternalSecret`, restart the pods that use it.
- With TeslaMateApi, the database password must not contain spaces, single quotes or backslashes.

### Exposing the web interfaces

`teslamate`, `grafana` and `teslamateApi` can each be exposed through the Gateway API or an Ingress.

```yaml
teslamate:
  httpRoute:
    enabled: true
    parentRefs:
      - name: my-gateway
        namespace: gateway
    hostnames: [teslamate.example.com]
```

```yaml
teslamate:
  ingress:
    enabled: true
    className: my-ingress-class
    hosts:
      - host: teslamate.example.com
        paths: [{path: /, pathType: Prefix}]
    tls:
      - secretName: teslamate-tls
        hosts: [teslamate.example.com]
```

> [!WARNING]
> TeslaMate has no login, and TeslaMateApi returns all recorded data without a token. Let your gateway or ingress controller handle authentication, for example with `httpRoute.filters` or `ingress.annotations`.

For Grafana, also set `grafana.rootUrl` to its public URL.

### Using an existing PostgreSQL server

```yaml
postgresql:
  enabled: false
database:
  host: postgresql.example.com
  name: teslamate
  sslMode: require
  credentials:
    username: teslamate
    password: my-password
```

TeslaMate supports PostgreSQL 16.7+, 17.3+, 18 and 19. The database and its user must exist.

**First start:** TeslaMate creates the PostgreSQL extensions `cube` and `earthdistance`, which requires superuser rights. Creating the extensions beforehand is not enough. Grant the rights before you install the chart:

```sql
ALTER ROLE teslamate SUPERUSER;
```

Once TeslaMate is running, revoke them:

```sql
ALTER ROLE teslamate NOSUPERUSER;
```

**TLS:** `sslMode` accepts `disable`, `require`, `verify-ca` and `verify-full`. The last two check the server certificate and need its CA:

```yaml
database:
  sslMode: verify-full
  ca:
    existingSecret: my-database-ca # or existingConfigMap, or value with the PEM text
    key: ca.crt
```

### Using an existing MQTT broker

```yaml
mosquitto:
  enabled: false
mqtt:
  host: mqtt.example.com
  credentials:
    username: teslamate
    password: my-password
```

- If your broker restricts topics, allow the user to publish to `teslamate/#` and `homeassistant/#`. TeslaMateApi uses the same user and also needs to subscribe to `teslamate/#`.
- For a broker without authentication, set `mqtt.auth: false`.
- For TLS, set `mqtt.tls.enabled: true`. TeslaMate only knows public certificate authorities; with a private one, also set `mqtt.tls.acceptInvalidCerts: true`.
- To run without MQTT, set `mqtt.enabled: false`.

### Using an existing Grafana

```yaml
grafana:
  enabled: false
dashboards:
  enabled: true
  provisioner: sidecar # or operator
```

This installs the TeslaMate dashboards and their datasource.

- **`sidecar`** creates labelled ConfigMaps and a Secret for the sidecar of the Grafana Helm chart. The settings your Grafana needs are listed in [existing-grafana.yaml](https://github.com/dannyyy/teslamate-helm/blob/main/examples/existing-grafana.yaml). If `database.credentials` uses an existing Secret, the chart cannot read the password. Make it available to your Grafana as an environment variable and set its name in `dashboards.datasource.passwordEnv`.
- **`operator`** creates `GrafanaDashboard` and `GrafanaDatasource` resources for the Grafana Operator. Select your instance with `dashboards.operator.instanceSelector`.

If you use the PostgreSQL of this chart, allow your Grafana to connect to it in `postgresql.networkPolicy.extraIngress`.

### TeslaMateApi

```yaml
teslamateApi:
  enabled: true
```

To control your car through the API, enable the commands you need. They require a token with at least 32 characters:

```yaml
teslamateApi:
  enabled: true
  auth:
    token: "<at least 32 characters>"
  commands:
    enabled: true
    allowList: [/wake_up, /command/flash_lights]
```

### Storage

PostgreSQL, Grafana and Mosquitto store their data in PersistentVolumeClaims. Each has a `persistence` block:

```yaml
postgresql:
  persistence:
    size: 20Gi
    storageClass: my-storage-class
    # existingClaim: my-claim
```

TeslaMate can use two more volumes, both disabled by default:

- `teslamate.persistence.srtm` keeps downloaded elevation data across restarts.
- `teslamate.persistence.import` holds files to [import from TeslaFi](https://docs.teslamate.org/docs/import/teslafi).

The bundled PostgreSQL is a single instance without backups.

### Network policies

By default, PostgreSQL and Mosquitto only accept connections from the components of this chart, and outgoing traffic is limited to what each component needs. The web interfaces are reachable from the whole cluster. Common adjustments:

```yaml
# Only the gateway may reach TeslaMate
teslamate:
  networkPolicy:
    ingressFrom:
      - namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: gateway}}

# Let clients in another namespace use the broker
mosquitto:
  networkPolicy:
    extraIngress:
      - from:
          - namespaceSelector: {matchLabels: {kubernetes.io/metadata.name: home-automation}}
        ports:
          - {port: 1883, protocol: TCP}
```

Set `networkPolicy.enabled: false` to create no policies at all.

### TeslaMate settings

Any [environment variable of TeslaMate](https://docs.teslamate.org/docs/configuration/environment_variables) can be set in `teslamate.config`:

```yaml
timezone: Europe/Berlin
teslamate:
  config:
    MQTT_HOME_ASSISTANT_DISCOVERY: "true"
    DEFAULT_GEOFENCE: Somewhere
```

`grafana.config` and `teslamateApi.config` do the same for the other two. For sensitive values, use `extraEnv` with a `secretKeyRef`.

## Parameters

The tables show the most important parameters. [values.yaml](https://github.com/dannyyy/teslamate-helm/blob/main/charts/teslamate/values.yaml) lists all of them.

### General

| Parameter | Description | Default |
| --- | --- | --- |
| `nameOverride` | Overrides the chart name in resource names | `""` |
| `fullnameOverride` | Overrides the prefix of all resource names | `""` |
| `commonLabels` | Labels for all resources | `{}` |
| `commonAnnotations` | Annotations for all resources | `{}` |
| `imageRegistry` | Registry to use for all images, such as a mirror | `""` |
| `imagePullSecrets` | Secrets for private registries | `[]` |
| `timezone` | Time zone of TeslaMate, TeslaMateApi and Grafana | `Etc/UTC` |
| `networkPolicy.enabled` | Create network policies | `true` |
| `networkPolicy.restrictEgress` | Also restrict outgoing traffic | `true` |
| `extraObjects` | Additional manifests to install | `[]` |

### Credentials

| Parameter | Description | Default |
| --- | --- | --- |
| `encryption.key` | Key that encrypts the Tesla API tokens | `""` |
| `externalSecrets.secretStoreRef.name` | Default store for all `ExternalSecret` resources | `""` |
| `externalSecrets.secretStoreRef.kind` | `SecretStore` or `ClusterSecretStore` | `ClusterSecretStore` |
| `externalSecrets.refreshInterval` | How often secrets are refreshed | `1h` |
| `externalSecrets.apiVersion` | API version of the `ExternalSecret` resources | `external-secrets.io/v1` |

### Database

| Parameter | Description | Default |
| --- | --- | --- |
| `postgresql.enabled` | Install PostgreSQL | `true` |
| `postgresql.parameters` | Server parameters, such as `shared_buffers: 256MB` | `{}` |
| `postgresql.persistence.size` | Size of the volume | `10Gi` |
| `database.host` | Host of an existing server | `""` |
| `database.port` | Port of an existing server | `5432` |
| `database.name` | Name of the database | `teslamate` |
| `database.sslMode` | `disable`, `require`, `verify-ca` or `verify-full` | `disable` |
| `database.credentials.username` | Database user | `teslamate` |
| `database.credentials.password` | Database password | `""` |

### MQTT

| Parameter | Description | Default |
| --- | --- | --- |
| `mosquitto.enabled` | Install Mosquitto | `true` |
| `mosquitto.extraConfig` | Additional lines for `mosquitto.conf` | `""` |
| `mosquitto.persistence.size` | Size of the volume | `1Gi` |
| `mqtt.enabled` | Publish to MQTT | `true` |
| `mqtt.host` | Host of an existing broker | `""` |
| `mqtt.port` | Port of an existing broker, by default 1883, or 8883 with TLS | `""` |
| `mqtt.namespace` | Adds a namespace to the topics: `teslamate/<namespace>/cars/...` | `""` |
| `mqtt.auth` | The broker requires a login | `true` |
| `mqtt.tls.enabled` | Connect with TLS | `false` |
| `mqtt.tls.acceptInvalidCerts` | Accept certificates of private authorities | `false` |
| `mqtt.credentials.username` | MQTT user | `teslamate` |
| `mqtt.credentials.password` | MQTT password | `""` |

### TeslaMate

| Parameter | Description | Default |
| --- | --- | --- |
| `teslamate.config` | Additional environment variables | `{}` |
| `teslamate.virtualHost` | Public host name, by default the first host of the HTTPRoute or Ingress | `""` |
| `teslamate.persistence.srtm.enabled` | Keep downloaded elevation data | `false` |
| `teslamate.persistence.import.enabled` | Volume for files to import | `false` |

### Grafana

| Parameter | Description | Default |
| --- | --- | --- |
| `grafana.enabled` | Install Grafana with the TeslaMate dashboards | `true` |
| `grafana.rootUrl` | Public URL | `""` |
| `grafana.admin.username` | Administrator | `admin` |
| `grafana.admin.password` | Password of the administrator | `""` |
| `grafana.config` | Additional environment variables, such as `GF_AUTH_ANONYMOUS_ENABLED` | `{}` |
| `grafana.persistence.size` | Size of the volume | `1Gi` |
| `dashboards.enabled` | Install the dashboards into an existing Grafana | `false` |
| `dashboards.provisioner` | `sidecar` or `operator` | `sidecar` |
| `dashboards.namespace` | Namespace of the sidecar resources, by default the one of the release | `""` |
| `dashboards.exclude` | Dashboards to leave out, such as `dutch-tax` | `[]` |
| `dashboards.datasource.enabled` | Install the datasource as well | `true` |
| `dashboards.datasource.host` | Database host as seen from Grafana, if it differs | `""` |

### TeslaMateApi

| Parameter | Description | Default |
| --- | --- | --- |
| `teslamateApi.enabled` | Install TeslaMateApi | `false` |
| `teslamateApi.auth.token` | Token for commands, at least 32 characters | `""` |
| `teslamateApi.commands.enabled` | Allow commands to the car | `false` |
| `teslamateApi.commands.allowList` | Commands to allow | `[]` |
| `teslamateApi.config` | Additional environment variables | `{}` |

### Settings of every component

These are available below `teslamate`, `teslamateApi`, `grafana`, `postgresql` and `mosquitto`, for example `grafana.resources`:

| Parameter | Description |
| --- | --- |
| `fullnameOverride` | Name of the component's resources |
| `replicas` | Number of pods. TeslaMate, PostgreSQL and Mosquitto allow at most 1 |
| `image.registry`, `image.repository`, `image.tag`, `image.digest`, `image.pullPolicy` | Container image |
| `service.type`, `service.port`, `service.nodePort`, `service.annotations` | Service |
| `resources` | CPU and memory |
| `extraEnv`, `extraEnvFrom` | Additional environment variables in Kubernetes syntax |
| `extraVolumes`, `extraVolumeMounts` | Additional volumes |
| `initContainers`, `sidecars` | Additional containers |
| `podSecurityContext`, `securityContext` | Security settings of the pod and the container |
| `serviceAccount.create`, `serviceAccount.name`, `serviceAccount.annotations` | ServiceAccount |
| `networkPolicy.extraIngress`, `networkPolicy.extraEgress` | Additional network policy rules |
| `startupProbe`, `livenessProbe`, `readinessProbe` | Health checks |
| `podAnnotations`, `podLabels` | Metadata of the pods |
| `nodeSelector`, `tolerations`, `affinity`, `topologySpreadConstraints`, `priorityClassName` | Scheduling |

`teslamate`, `teslamateApi` and `grafana` also support `httpRoute`, `ingress`, `podDisruptionBudget` and `networkPolicy.ingressFrom`.
