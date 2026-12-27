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

## Maintenance

| What | How | Merge |
| --- | --- | --- |
| New TeslaMate release | [Daily workflow](.github/workflows/update-teslamate.yaml) opens a pull request. By hand: `hack/update-teslamate.sh <version>` | Manual, because migrations can hardly be undone |
| PostgreSQL, Mosquitto, TeslaMateApi | [Renovate](.github/renovate.json) | Fixes automatically, other versions manual |
| Major version of PostgreSQL | Not proposed | Needs a dump and restore |
| GitHub Actions, CI tools, test image | Renovate | Automatic, except major versions |
| CloudNativePG, External Secrets, Traefik | [Weekly test](.github/workflows/integration.yaml) with their latest versions | Opens an issue if it fails |

Every pull request is linted, unit-tested, installed in kind and upgraded from the last release.

### Release

Every change to the chart needs a new `version` in `charts/teslamate/Chart.yaml`; CI checks this, and the bots do it themselves. Merging to `main` publishes a new version to GHCR and creates the tag and the GitHub release.

### One-time setup

1. Install the [Renovate app](https://github.com/apps/renovate) for this repository.
2. Allow GitHub Actions to create pull requests: _Settings → Actions → General → Workflow permissions_.
3. After the first release, make the package public in its settings, if clusters should pull it without credentials.
4. Recommended: protect `main` and require the three CI jobs.

## License

Apache-2.0, except `charts/teslamate/files/dashboards`: these files come unmodified from TeslaMate and are licensed under AGPL-3.0-or-later (see `LICENSE` and `NOTICE` there).
