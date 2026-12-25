#!/usr/bin/env bash
# Despliega las 3 variantes (leyden, jvm, native) en el namespace leyden-bench-apps.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RESOURCES_DIR="$SCRIPT_DIR/../resources"
ENV_FILE="${ENV_FILE:-$SCRIPT_DIR/../../../docker-compose/.env}"
NAMESPACE="leyden-bench-apps"
KUBE_CONTEXT="${KUBE_CONTEXT:-kind-k8s-demos-cluster}"
SECRET_FILE="$RESOURCES_DIR/secret-neon.yaml"
KUBECTL=(kubectl --context "$KUBE_CONTEXT")

log() { echo "[apply] $*"; }

if [[ ! -f "$ENV_FILE" ]]; then
  echo "ERROR: no existe $ENV_FILE (copiar docker-compose/.env.example a .env y rellenar)." >&2
  exit 1
fi

# Lee KEY=VALUE sin evaluar el contenido (la DB_URL lleva '&').
read_env() {
  local key="$1"
  grep -E "^${key}=" "$ENV_FILE" | tail -n 1 | cut -d= -f2- | tr -d '\r'
}

DB_URL="$(read_env DB_URL)"
DB_USER="$(read_env DB_USER)"
DB_PASSWORD="$(read_env DB_PASSWORD)"
for var in DB_URL DB_USER DB_PASSWORD; do
  if [[ -z "${!var}" ]]; then
    echo "ERROR: falta $var en $ENV_FILE" >&2
    exit 1
  fi
done

# El Secret contiene credenciales: se genera, se aplica y se borra del disco.
cleanup() { rm -f "$SECRET_FILE"; }
trap cleanup EXIT

log "Cargando imagenes en Kind..."
"$SCRIPT_DIR/kind-load.sh"

log "Creando/actualizando namespace $NAMESPACE..."
"${KUBECTL[@]}" apply -f "$RESOURCES_DIR/namespace.yaml"

log "Generando Secret neon-postgres desde $ENV_FILE..."
"${KUBECTL[@]}" create secret generic neon-postgres \
  --namespace "$NAMESPACE" \
  --from-literal="DB_URL=$DB_URL" \
  --from-literal="DB_USER=$DB_USER" \
  --from-literal="DB_PASSWORD=$DB_PASSWORD" \
  --dry-run=client -o yaml > "$SECRET_FILE"
"${KUBECTL[@]}" apply -f "$SECRET_FILE"

log "Aplicando Deployments y Services..."
for file in deployment-leyden.yaml deployment-jvm.yaml deployment-native.yaml \
            service-leyden.yaml service-jvm.yaml service-native.yaml; do
  "${KUBECTL[@]}" apply -f "$RESOURCES_DIR/$file"
done

for dep in fraud-detector-leyden fraud-detector-jvm fraud-detector-native; do
  log "Esperando rollout de $dep..."
  "${KUBECTL[@]}" rollout status "deployment/$dep" -n "$NAMESPACE" --timeout=120s
done

log "Estado final:"
"${KUBECTL[@]}" get pods,services -n "$NAMESPACE" -o wide
