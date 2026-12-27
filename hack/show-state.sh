#!/usr/bin/env bash
# Prints what is needed to understand a failed CI run. Usage: hack/show-state.sh <namespace>...
set -uo pipefail
sudo -n dmesg 2>/dev/null | grep 'apparmor="DENIED"' | tail -20
for ns in "$@"; do
  echo "=== $ns"
  kubectl -n "$ns" get pods,pvc,events
  for pod in $(kubectl -n "$ns" get pods -o name); do
    kubectl -n "$ns" logs "$pod" --all-containers --prefix --tail 50
  done
done
exit 0
