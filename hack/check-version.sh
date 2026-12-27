#!/usr/bin/env bash
# Fails if the chart differs from the release that already uses its version number.
# Such a change would be merged but never published. Needs the git tags.
set -euo pipefail
cd "$(dirname "$0")/.."

version="$(sed -n 's/^version: //p' charts/teslamate/Chart.yaml)"
if ! git rev-parse -q --verify "refs/tags/v$version" >/dev/null; then
  echo "version $version is not released yet"
elif git diff --quiet "v$version" -- charts/teslamate ':!charts/teslamate/tests' ':!charts/teslamate/README.md'; then
  echo "chart is unchanged since v$version"
else
  echo "::error::the chart has changed since v$version: increase version in charts/teslamate/Chart.yaml" >&2
  exit 1
fi
