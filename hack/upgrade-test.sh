#!/usr/bin/env bash
# Installs the last released chart, upgrades to the working tree and checks that the data is still there.
# Usage: hack/upgrade-test.sh   (needs a cluster and the git tags)
set -euo pipefail
cd "$(dirname "$0")/.."

ns=teslamate-upgrade
last="$(git tag --list 'v[0-9]*' --sort=-v:refname | head -1)"
[ -n "$last" ] || { echo "::notice::no release yet, nothing to upgrade from"; exit 0; }
old="$(mktemp -d)"
trap 'rm -rf "$old"' EXIT
git archive "$last" charts examples/quickstart.yaml | tar -x -C "$old"

sql() {
  kubectl -n "$ns" exec statefulset/teslamate-postgresql -- psql -U teslamate -Atqc "$1"
}

echo "--- install $last"
kubectl create namespace "$ns"
kubectl label namespace "$ns" pod-security.kubernetes.io/enforce=restricted
helm install teslamate "$old/charts/teslamate" -n "$ns" -f "$old/examples/quickstart.yaml" --wait --timeout 4m >/dev/null
sql "create table upgrade_marker as select 42 as value"

echo "--- upgrade to the working tree"
helm upgrade teslamate charts/teslamate -n "$ns" -f examples/quickstart.yaml --wait --timeout 4m >/dev/null
helm test teslamate -n "$ns" >/dev/null
[ "$(sql "select value from upgrade_marker")" = 42 ] || { echo "::error::data is lost after the upgrade" >&2; exit 1; }
echo "upgrade from $last works, data is still there"
