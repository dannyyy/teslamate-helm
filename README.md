# TeslaMate Helm Chart

[TeslaMate](https://github.com/teslamate-org/teslamate) is a self-hosted data logger for your Tesla. It records drives, charges, battery health and software updates, and shows them in Grafana dashboards. Your data stays on your own infrastructure.

This Helm chart runs TeslaMate on Kubernetes, with everything it needs or with services you already have.

## Features

- **Complete or modular:** installs PostgreSQL, the Mosquitto MQTT broker and Grafana with all TeslaMate dashboards, or connects to your existing ones
- **TeslaMateApi:** optionally adds a [REST API](https://github.com/tobiasehlert/teslamateapi) for your data
- **Dashboards for an existing Grafana:** through the dashboard sidecar or the Grafana Operator
- **Flexible exposure:** Gateway API (`HTTPRoute`) or `Ingress`
- **Your choice for secrets:** plain values, existing Secrets or the External Secrets Operator
- **Secure by default:** unprivileged containers with a read-only file system, and network policies for every component

## Getting started

You need Kubernetes 1.25+, Helm 3.8+ and a default StorageClass.

Create a `values.yaml` with your own passwords:

```yaml
encryption:
  key: "<long random string>" # encrypts your Tesla API tokens, e.g. from: openssl rand -base64 48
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

Install the chart:

```bash
helm install teslamate oci://ghcr.io/dannyyy/charts/teslamate \
  --namespace teslamate --create-namespace \
  --values values.yaml
```

Open TeslaMate at <http://localhost:4000> and sign in with your [Tesla API tokens](https://docs.teslamate.org/docs/installation/tokens):

```bash
kubectl port-forward -n teslamate service/teslamate 4000:4000
```

Grafana is available in the same way: `service/teslamate-grafana`, port 3000.

> [!WARNING]
> TeslaMate has no login. Anyone who can open it sees where your car has been. Put authentication in front of it before you expose it.

## Configuration

The [chart documentation](charts/teslamate/README.md) explains all options. These examples are a good starting point:

| Example | Description |
| --- | --- |
| [quickstart.yaml](examples/quickstart.yaml) | Everything installed by the chart, including TeslaMateApi |
| [selfhosted-dependencies.yaml](examples/selfhosted-dependencies.yaml) | Your own PostgreSQL server, MQTT broker and gateway |
| [existing-grafana.yaml](examples/existing-grafana.yaml) | TeslaMate dashboards in your own Grafana |

## Support

Please [open an issue](https://github.com/dannyyy/teslamate-helm/issues) for problems with the chart. For questions about TeslaMate itself, see the [TeslaMate documentation](https://docs.teslamate.org).

This is a community project. It is not affiliated with TeslaMate or Tesla.

## License

[Apache License 2.0](LICENSE). The included [dashboards](charts/teslamate/files/dashboards) are part of TeslaMate and licensed under the [AGPL-3.0](charts/teslamate/files/dashboards/LICENSE).
