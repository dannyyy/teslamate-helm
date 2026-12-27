#!/usr/bin/env bash
# Tests examples/cnpg-vernemq-eso-traefik.yaml against the latest CloudNativePG, External Secrets,
# Traefik and Gateway API. Needs an empty throwaway cluster such as kind.
set -euo pipefail
cd "$(dirname "$0")/../.."

fail() { echo "::error::$*" >&2; exit 1; }
check() { # description, expected, actual
  [ "$2" = "$3" ] || fail "$1: expected '$2', got '$3'"
  echo "ok: $1"
}
psql_admin() { kubectl -n postgresql exec my-cluster-1 -c postgres -- psql -Atqc "$1"; }
# Waits for all given background jobs and fails if one of them failed.
wait_all() { local pid; for pid in "$@"; do wait "$pid"; done; }

echo "--- operators"
kubectl apply --server-side -f https://github.com/kubernetes-sigs/gateway-api/releases/latest/download/standard-install.yaml >/dev/null
pids=()
helm install cnpg cloudnative-pg --repo https://cloudnative-pg.github.io/charts -n cnpg-system --create-namespace --wait --timeout 4m >/dev/null & pids+=($!)
helm install external-secrets external-secrets --repo https://charts.external-secrets.io -n external-secrets --create-namespace --wait --timeout 4m >/dev/null & pids+=($!)
helm install traefik traefik --repo https://traefik.github.io/charts -n traefik --create-namespace --wait --timeout 4m >/dev/null \
  --set providers.kubernetesGateway.enabled=true --set gateway.listeners.web.namespacePolicy.from=All --set service.spec.type=ClusterIP & pids+=($!)
wait_all "${pids[@]}"
helm list -A

echo "--- existing services"
kubectl apply -f hack/integration/services.yaml >/dev/null
pids=()
kubectl -n postgresql wait cluster/my-cluster --for=condition=Ready --timeout 4m & pids+=($!)
kubectl -n vernemq rollout status deployment/vernemq --timeout 4m & pids+=($!)
wait_all "${pids[@]}"

echo "--- chart"
# The gateway of the Traefik chart only has a plain HTTP listener.
values="$(mktemp)"
sed 's/sectionName: websecure/sectionName: web/' examples/cnpg-vernemq-eso-traefik.yaml >"$values"
psql_admin 'ALTER ROLE teslamate SUPERUSER'
helm install teslamate charts/teslamate -n teslamate -f "$values" --wait --timeout 4m >/dev/null
psql_admin 'ALTER ROLE teslamate NOSUPERUSER'
kubectl -n teslamate rollout restart deployment/teslamate >/dev/null
kubectl -n teslamate rollout status deployment/teslamate --timeout 2m

echo "--- checks"
kubectl -n traefik port-forward service/traefik 18000:80 >/dev/null &
forward=$!
trap 'kill $forward; rm -f "$values"' EXIT
status() { # host, path, further curl arguments
  local host="$1" path="$2"; shift 2
  curl -s -o /dev/null -w '%{http_code}' --retry 10 --retry-connrefused --retry-delay 1 -H "Host: $host.example.com" "$@" "http://localhost:18000$path"
}
check "TeslaMate asks for a login" 401 "$(status teslamate /sign_in)"
check "TeslaMate answers after the login" 200 "$(status teslamate /sign_in -u u:password)"
check "TeslaMateApi asks for a login" 401 "$(status teslamate-api /api/v1/cars)"
check "TeslaMateApi answers after the login" 200 "$(status teslamate-api /api/v1/cars -u u:password)"
check "Grafana answers" 200 "$(status teslamate-grafana /api/health)"
check "database connections use TLS" t "$(psql_admin "select bool_and(ssl) from pg_stat_ssl join pg_stat_activity using (pid) where usename = 'teslamate'")"
for _ in $(seq 20); do
  log="$(kubectl -n teslamate logs deployment/teslamate)"
  [[ "$log" == *"MQTT connection has been established"* ]] && mqtt=connected && break
  sleep 1
done
check "TeslaMate is connected to the broker" connected "${mqtt:-disconnected}"
