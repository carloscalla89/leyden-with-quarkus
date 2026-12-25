#!/usr/bin/env bash
# Ejecuta migraciones Flyway sobre PostgreSQL (Neon o local) usando solo Docker.
# Independiente de Kubernetes, docker-compose y cualquier herramienta de CI/CD.
#
# Uso: ./flyway/migrate.sh [migrate|info|validate|clean]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_FILE="${FLYWAY_ENV:-$SCRIPT_DIR/.env}"
COMMAND="${1:-migrate}"

log() { echo "[flyway] $*"; }

case "$COMMAND" in
  migrate|info|validate|clean) ;;
  -h|--help)
    echo "Uso: $0 [migrate|info|validate|clean]"
    echo "  migrate  (default) aplica las migraciones pendientes"
    echo "  info     muestra el estado de las migraciones"
    echo "  validate valida las migraciones aplicadas contra los SQL de flyway/sql"
    echo "  clean    elimina todos los objetos del esquema (peligroso)"
    exit 0
    ;;
  *)
    echo "ERROR: subcomando desconocido '$COMMAND'." >&2
    echo "Uso: $0 [migrate|info|validate|clean]" >&2
    exit 1
    ;;
esac

if [[ ! -f "$ENV_FILE" ]]; then
  echo "ERROR: no existe $ENV_FILE." >&2
  echo "       Copia $SCRIPT_DIR/.env.example a $ENV_FILE y rellena las credenciales." >&2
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

if ! command -v docker >/dev/null 2>&1; then
  echo "ERROR: 'docker' no esta en el PATH." >&2
  exit 1
fi

EXTRA_ARGS=()
if [[ "$COMMAND" == "clean" ]]; then
  echo "AVISO: 'clean' borrara todos los objetos del esquema en:" >&2
  echo "       $DB_URL" >&2
  read -r -p "Escribe 'yes' para continuar: " answer
  if [[ "$answer" != "yes" ]]; then
    echo "[flyway] Cancelado."
    exit 1
  fi
  # Flyway 10+ deshabilita clean por defecto.
  EXTRA_ARGS=(-cleanDisabled=false)
fi

# En Windows (Git Bash/MSYS) hay que convertir la ruta del host y evitar que
# se reescriba el destino del contenedor (/flyway/sql).
SQL_DIR="$SCRIPT_DIR/sql"
if command -v cygpath >/dev/null 2>&1; then
  SQL_DIR="$(cygpath -m "$SQL_DIR")"
fi

log "Ejecutando '$COMMAND' contra $DB_URL ..."
MSYS_NO_PATHCONV=1 docker run --rm \
  -v "${SQL_DIR}:/flyway/sql:ro" \
  -e FLYWAY_URL="$DB_URL" \
  -e FLYWAY_USER="$DB_USER" \
  -e FLYWAY_PASSWORD="$DB_PASSWORD" \
  -e FLYWAY_LOCATIONS="filesystem:/flyway/sql" \
  flyway/flyway:11 \
  "${EXTRA_ARGS[@]}" "$COMMAND"

log "Listo."
