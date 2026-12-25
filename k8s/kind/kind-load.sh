#!/usr/bin/env bash
# Carga las 3 imagenes de system-fraud-detector-service en el cluster Kind.
set -euo pipefail

KIND_CLUSTER="${KIND_CLUSTER:-k8s-demos-cluster}"
IMAGES=(
  "system-fraud-detector-service:leyden"
  "system-fraud-detector-service:jvm"
  "system-fraud-detector-service:native"
)

if ! command -v kind >/dev/null 2>&1; then
  echo "ERROR: 'kind' no esta en el PATH." >&2
  exit 1
fi

if ! kind get clusters | grep -qx "$KIND_CLUSTER"; then
  echo "ERROR: el cluster kind '$KIND_CLUSTER' no existe." >&2
  echo "       Crear uno con: kind create cluster --name $KIND_CLUSTER" >&2
  exit 1
fi

for image in "${IMAGES[@]}"; do
  if ! docker image inspect "$image" >/dev/null 2>&1; then
    echo "ERROR: falta la imagen local '$image'." >&2
    echo "       Construirla con: (cd docker-compose && docker compose build)" >&2
    exit 1
  fi
  echo "[kind-load] Cargando $image en '$KIND_CLUSTER'..."
  kind load docker-image "$image" --name "$KIND_CLUSTER"
done

echo "[kind-load] Imagenes cargadas en el cluster '$KIND_CLUSTER'."
