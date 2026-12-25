#!/usr/bin/env bash
# Muestra la memoria/CPU asignada (requests/limits) y en uso de los pods
# del namespace leyden-bench-apps en el cluster Kind.
set -euo pipefail

NAMESPACE="leyden-bench-apps"
KUBE_CONTEXT="${KUBE_CONTEXT:-kind-k8s-demos-cluster}"
KUBECTL=(kubectl --context "$KUBE_CONTEXT")

if ! command -v kubectl >/dev/null 2>&1; then
  echo "ERROR: 'kubectl' no esta en el PATH." >&2
  exit 1
fi

echo "=== Asignacion (requests / limits) ==="
"${KUBECTL[@]}" get pods -n "$NAMESPACE" -o custom-columns="\
NAME:.metadata.name,\
VARIANT:.metadata.labels.variant,\
CPU-REQUEST:.spec.containers[0].resources.requests.cpu,\
CPU-LIMIT:.spec.containers[0].resources.limits.cpu,\
MEM-REQUEST:.spec.containers[0].resources.requests.memory,\
MEM-LIMIT:.spec.containers[0].resources.limits.memory"
echo
echo "=== Uso en vivo (metrics-server) ==="
if ! "${KUBECTL[@]}" top pods -n "$NAMESPACE" 2>/dev/null; then
  echo "AVISO: metrics-server no esta instalado o aun no tiene metricas." >&2
  echo "Instalalo en Kind con:" >&2
  echo "  kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml" >&2
  echo "  kubectl -n kube-system patch deployment metrics-server --type='json' \\" >&2
  echo "    -p='[{\"op\":\"add\",\"path\":\"/spec/template/spec/containers/0/args/-\",\"value\":\"--kubelet-insecure-tls\"}]'" >&2
  exit 1
fi
