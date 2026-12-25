# Migraciones Flyway

Migraciones SQL versionadas (`flyway/sql/V*__*.sql`) y script autónomo para
aplicarlas a cualquier PostgreSQL (Neon serverless o local) usando **solo Docker**.

No depende de Kubernetes, `docker-compose` ni CI/CD: puede ejecutarse manualmente
desde cualquier máquina con Docker.

## Archivos

| Archivo | Uso |
|---|---|
| `sql/` | Migraciones versionadas (p. ej. `V1__create_fraud_alert.sql`) |
| `migrate.sh` | Script que ejecuta Flyway en la imagen oficial `flyway/flyway:11` |
| `.env` | Credenciales (`DB_URL`, `DB_USER`, `DB_PASSWORD`) — **no versionado** |
| `.env.example` | Plantilla de `.env` |

## Configurar credenciales

```bash
cp flyway/.env.example flyway/.env
# Editar flyway/.env con la URL, usuario y password de la base de datos
```

Variables requeridas en `flyway/.env`:

```env
DB_URL=jdbc:postgresql://<host>:<port>/<db>?sslmode=require
DB_USER=<usuario>
DB_PASSWORD=<password>
```

Puedes apuntar a otro archivo `.env` con `FLYWAY_ENV=/ruta/a/otro.env`.

## Uso

```bash
./flyway/migrate.sh              # aplica migraciones pendientes (default: migrate)
./flyway/migrate.sh info         # estado de las migraciones
./flyway/migrate.sh validate     # valida migraciones aplicadas contra los SQL
./flyway/migrate.sh clean        # elimina todos los objetos del esquema (pide confirmacion)
```

- **Idempotente**: Flyway registra el historial en `flyway_schema_history`; volver a
  ejecutar `migrate` solo aplica las migraciones nuevas (`V2__...`, `V3__...`).
- **Nuevas migraciones**: agrega el archivo `V<n>__descripcion.sql` en `flyway/sql/` y
  vuelve a ejecutar `./flyway/migrate.sh`.
- **Portable**: solo requiere Docker; el script usa `flyway/flyway:11` con
  `flyway/sql` montado en `/flyway/sql:ro`.

## Notas

- En los contenedores de la app (`prod`) Flyway **no** migra al arrancar
  (`quarkus.flyway.migrate-at-start=false`); el esquema se gestiona con este script
  u otra ejecución externa de Flyway.
- El script no está referenciado por `docker-compose/` ni por `k8s/kind/`: es
  independiente del mecanismo de despliegue.
