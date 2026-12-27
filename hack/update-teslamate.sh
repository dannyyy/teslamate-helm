#!/usr/bin/env bash
# Updates the chart to a TeslaMate release: appVersion, chart version and dashboards.
# Usage: hack/update-teslamate.sh 4.7.0
set -euo pipefail
cd "$(dirname "$0")/.."

new="${1:?usage: $0 <teslamate-version, e.g. 4.7.0>}"
[[ "$new" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "not a release version: $new" >&2; exit 1; }
chart=charts/teslamate/Chart.yaml
old="$(sed -n 's/^appVersion: "\(.*\)"$/\1/p' "$chart")"
[ "$old" != "$new" ] || { echo "already at $new"; exit 0; }
[ "$(printf '%s\n' "$old" "$new" | sort -V | tail -1)" = "$new" ] || { echo "$new is older than $old" >&2; exit 1; }

hack/sync-dashboards.sh "$new"

# A TeslaMate patch release is a patch of the chart, everything else a minor version.
IFS=. read -r major minor patch <<<"$(sed -n 's/^version: //p' "$chart")"
if [ "${old%.*}" = "${new%.*}" ]; then
  version="$major.$minor.$((patch + 1))"
else
  version="$major.$((minor + 1)).0"
fi
sed -e "s/^version: .*/version: $version/" -e "s/^appVersion: .*/appVersion: \"$new\"/" "$chart" >"$chart.tmp"
mv "$chart.tmp" "$chart"
echo "chart $version with TeslaMate $new"
