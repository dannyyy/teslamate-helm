# TeslaMate Helm chart

Helm chart for [TeslaMate](https://docs.teslamate.org), a self-hosted data logger for your Tesla. Grafana, PostgreSQL, Mosquitto and [TeslaMateApi](https://github.com/tobiasehlert/teslamateapi) can be installed with it, or existing services can be used.

- [Chart documentation](charts/teslamate/README.md)
- [Example values](examples), including one for CloudNativePG, VerneMQ, External Secrets and Traefik

```bash
helm install teslamate oci://ghcr.io/dannyyy/charts/teslamate --version 0.1.0 \
  -n teslamate --create-namespace -f my-values.yaml
```

## Development

```bash
helm plugin install https://github.com/helm-unittest/helm-unittest
helm lint charts/teslamate -f examples/quickstart.yaml
helm unittest charts/teslamate
```

For a new TeslaMate release, set `appVersion` in `Chart.yaml` and run `hack/sync-dashboards.sh <version>`.

## Release

Set `version` in `charts/teslamate/Chart.yaml`, then push a matching tag, e.g. `v0.1.0`. The release workflow runs the tests and publishes the chart to GHCR. GitHub creates the package as private on the first release; make it public in the package settings if clusters should pull it without credentials.

## License

Apache-2.0, except `charts/teslamate/files/dashboards`: these files come unmodified from TeslaMate and are licensed under AGPL-3.0-or-later (see `LICENSE` and `NOTICE` there).
