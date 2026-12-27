# teslamate

Installs TeslaMate and, if wanted, its dependencies. Every option is described in [values.yaml](values.yaml).

| Component | Default | Use an existing one |
| --- | --- | --- |
| PostgreSQL | installed | `postgresql.enabled: false`, `database.host` |
| Mosquitto | installed | `mosquitto.enabled: false`, `mqtt.host` (or `mqtt.enabled: false`) |
| Grafana with dashboards | installed | `grafana.enabled: false`, `dashboards.enabled: true` |
| TeslaMateApi | not installed | `teslamateApi.enabled: true` installs it |

## Quick start

```yaml
encryption:
  key: "<openssl rand -base64 48>"
database:
  credentials: {password: "<password>"}
mqtt:
  credentials: {password: "<password>"}
grafana:
  admin: {password: "<password>"}
```

The chart never generates passwords. Random values would change on every sync with GitOps tools, and a changed encryption key makes the stored Tesla tokens unreadable.

## Credentials

These blocks all work the same way: `encryption`, `database.credentials`, `mqtt.credentials`, `grafana.admin`, `grafana.databaseCredentials` and `teslamateApi.auth`. Choose exactly one source for each.

```yaml
database:
  credentials:
    # 1. plain values
    username: teslamate
    password: secret

    # 2. a Secret you manage
    existingSecret: my-secret
    secretKeys: {username: username, password: password}

    # 3. an ExternalSecret rendered by the chart
    externalSecret:
      enabled: true
      data:
        password: {key: teslamate, property: database_password}
```

- Set the store once in `externalSecrets.secretStoreRef`.
- Without a reference for `username`, the user name comes from the values.
- Pods restart when plain values change, but not when an existing Secret or ExternalSecret changes. For that, use a tool such as Reloader and `podAnnotations`.
- The passwords for the bundled PostgreSQL and Grafana only apply on their first start. Change them in the application afterwards.
- TeslaMateApi cannot connect if the database password contains whitespace, single quotes or backslashes.

## Existing PostgreSQL

TeslaMate 4.6 supports PostgreSQL 16.7+, 17.3+, 18 and 19.

On the first start, the migrations drop and recreate the extensions `cube` and `earthdistance`. PostgreSQL only lets a superuser create `earthdistance`, and creating the extensions beforehand does not help. Grant the role temporarily. With CloudNativePG, on the primary:

```bash
kubectl -n <namespace> exec <cluster>-1 -c postgres -- psql -c 'ALTER ROLE teslamate SUPERUSER'
helm install ...   # wait until TeslaMate is ready
kubectl -n <namespace> exec <cluster>-1 -c postgres -- psql -c 'ALTER ROLE teslamate NOSUPERUSER'
```

`database.sslMode` applies to all components. `verify-ca` and `verify-full` need the CA in `database.ca`; for CloudNativePG that is `ca.crt` in the Secret `<cluster>-ca`. Secrets cannot be read across namespaces, so copy it or use `database.ca.value`.

## Existing MQTT broker

TeslaMate publishes to `teslamate/#`, and TeslaMateApi subscribes there. TeslaMate only trusts public CAs, so a broker with a private CA needs `mqtt.tls.acceptInvalidCerts: true`. TeslaMateApi exits while the broker is unreachable and recovers once it is back.

## Dashboards for an existing Grafana

`dashboards.enabled: true` installs the 24 dashboards and the datasource:

- `provisioner: sidecar` renders labelled ConfigMaps and a Secret for the sidecar of the grafana and kube-prometheus-stack charts. With `database.credentials.existingSecret`, the chart cannot read the password: provide it to your Grafana as an environment variable and name that in `dashboards.datasource.passwordEnv`.
- `provisioner: operator` renders `GrafanaDashboard` and `GrafanaDatasource` resources for the Grafana Operator.

Tested with the `grafana` chart 15.7.0 from grafana-community and with the Grafana Operator 5.26.0.

With the bundled PostgreSQL, also allow your Grafana in `postgresql.networkPolicy.extraIngress`. See [existing-grafana.yaml](../../examples/existing-grafana.yaml).

## Exposing the web interfaces

`teslamate`, `grafana` and `teslamateApi` each support `httpRoute` (Gateway API) and `ingress`.

**TeslaMate has no login, and TeslaMateApi only protects commands and logging with its token.** Put authentication in front of both, for example a Traefik Middleware through `httpRoute.filters` as in [cnpg-vernemq-eso-traefik.yaml](../../examples/cnpg-vernemq-eso-traefik.yaml).

## Security

- All pods meet the `restricted` Pod Security Standard and run with a read-only root filesystem.
- Each component has its own ServiceAccount without token and without any Role, because none of them uses the Kubernetes API.
- NetworkPolicies only open PostgreSQL and Mosquitto to their clients. The HTTP ports are open inside the cluster until you set `networkPolicy.ingressFrom` of the component. Outgoing traffic is limited to DNS, the database, the broker and, for TeslaMate, HTTPS. Allow anything else in `extraEgress`, for example a Nominatim server on another port.
- If Mosquitto reports `Unable to open config file` in kind on Ubuntu, the AppArmor profile of the host is in effect. Unload it with `sudo apparmor_parser -R /etc/apparmor.d/mosquitto`. Clusters whose container runtime applies its own AppArmor profile are not affected.
- The Erlang distribution of TeslaMate only listens on loopback, since its cookie is part of the public image.
- Grafana uses the same database user as TeslaMate. `grafana.databaseCredentials` sets a separate, read-only one.

## Storage

The claims of PostgreSQL and Grafana stay after `helm uninstall` (`persistence.retain`). `storageClass`, `volumeName` and `existingClaim` select the volume; a PersistentVolume of your own can go into `extraObjects`.

The bundled PostgreSQL is a single instance without backups. For a new major version, dump the database, change `postgresql.image.tag` and `postgresql.pgdata` together, and restore. Changing only the tag makes the server refuse to start, so no data is lost.
