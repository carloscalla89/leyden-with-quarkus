#!/usr/bin/env bash
# Elimina el namespace leyden-bench-apps (Deployments, Services, Secret, pods).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NAMESPACE="leyden-bench-apps"
KUBE_CONTEXT="${KUBE_CONTEXT:-kind-k8s-demos-cluster}"
KUBECTL=(kubectl --context "$KUBE_CONTEXT")

"${KUBECTL[@]}" delete namespace "$NAMESPACE" --ignore-not-found
rm -f "$SCRIPT_DIR/../resources/secret-neon.yaml"
echo "[delete] Namespace $NAMESPACE eliminado."
