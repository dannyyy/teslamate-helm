#!/usr/bin/env bash
# Vendors the Grafana dashboards of a TeslaMate release into the chart.
# Usage: hack/sync-dashboards.sh 4.6.0   (keep in step with appVersion)
set -euo pipefail

version="${1:?usage: $0 <teslamate-version, e.g. 4.6.0>}"
target="$(cd "$(dirname "$0")/.." && pwd)/charts/teslamate/files/dashboards"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

curl -fsSL "https://codeload.github.com/teslamate-org/teslamate/tar.gz/refs/tags/v${version}" |
  tar -xz -C "$tmp" --strip-components=1

src="$tmp/grafana/dashboards"
[ -f "$src/overview.json" ] || { echo "no dashboards found in v${version}" >&2; exit 1; }

rm -rf "$target"
mkdir -p "$target/main" "$target/internal" "$target/reports"
cp "$src"/*.json "$target/main/"
cp "$src"/internal/*.json "$target/internal/"
cp "$src"/reports/*.json "$target/reports/"
# The dashboards are AGPL-3.0-or-later; both files must travel with them.
cp "$tmp/LICENSE" "$tmp/NOTICE" "$target/"
echo "$version" >"$target/VERSION"
echo "synced $(find "$target" -name '*.json' | wc -l | tr -d ' ') dashboards from v${version}"
