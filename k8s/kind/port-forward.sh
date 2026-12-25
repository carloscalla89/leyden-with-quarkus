#!/usr/bin/env bash
# Expone los 3 Services localmente via port-forward:
#   localhost:8080 -> fraud-detector-leyden
#   localhost:8081 -> fraud-detector-jvm
#   localhost:8082 -> fraud-detector-native
set -euo pipefail

NAMESPACE="leyden-bench-apps"
KUBE_CONTEXT="${KUBE_CONTEXT:-kind-k8s-demos-cluster}"
KUBECTL=(kubectl --context "$KUBE_CONTEXT")

declare -a PIDS=()

cleanup() {
  echo
  echo "[port-forward] Deteniendo port-forwards..."
  for pid in "${PIDS[@]:-}"; do
    kill "$pid" 2>/dev/null || true
  done
  wait 2>/dev/null || true
}
trap cleanup EXIT INT TERM

check_port_free() {
  local port="$1"
  if (exec 3<>"/dev/tcp/127.0.0.1/${port}") 2>/dev/null; then
    exec 3>&- 3<&-
    echo "ERROR: localhost:${port} ya esta en uso." >&2
    echo "       Si tienes docker-compose arriba: (cd docker-compose && docker compose down)" >&2
    exit 1
  fi
}

start_pf() {
  local svc="$1" local_port="$2"
  check_port_free "$local_port"
  "${KUBECTL[@]}" -n "$NAMESPACE" port-forward "svc/$svc" "${local_port}:8080" >/dev/null 2>&1 &
  PIDS+=("$!")
  echo "[port-forward] localhost:${local_port} -> svc/${svc}:8080"
}

start_pf fraud-detector-leyden 8080
start_pf fraud-detector-jvm 8081
start_pf fraud-detector-native 8082

echo
echo "Health:"
echo "  curl http://localhost:8080/api/v1/system/fraud-detector-service/q/health/live"
echo "  curl http://localhost:8081/api/v1/system/fraud-detector-service/q/health/live"
echo "  curl http://localhost:8082/api/v1/system/fraud-detector-service/q/health/live"
echo
echo "Ctrl+C para detener los port-forwards."

wait
