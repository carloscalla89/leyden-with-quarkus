# Docker Compose — Benchmark JVM vs Leyden vs Native

Despliegue local en Docker Desktop de las **3 variantes** de
`system-fraud-detector-service`, todas conectadas al PostgreSQL serverless de Neon:

| Servicio | Variante | Puerto host | Imagen | Notas |
|---|---|---|---|---|
| `leyden` | JVM + **Project Leyden AOT cache** | `8080` | `system-fraud-detector-service:leyden` | Arranque rápido con JVM completa |
| `jvm` | JVM **fast-jar** clásica | `8081` | `system-fraud-detector-service:jvm` | Línea base (UBI9 + `run-java.sh`) |
| `native` | **Native Image** (GraalVM CE 25) | `8082` | `system-fraud-detector-service:native` | Micro-image, sin JVM ni healthcheck |

## Archivos

| Archivo | Uso |
|---|---|
| `Dockerfile.leyden` | Build multi-etapa: AOT cache (`-XX:AOTCache=app.aot`) |
| `Dockerfile.jvm` | Build multi-etapa: fast-jar + UBI9 OpenJDK 25 runtime |
| `Dockerfile.native` | Build multi-etapa: GraalVM native-image + micro-image UBI9 |
| `Dockerfile.*.dockerignore` | Exclusiones del contexto para cada build (BuildKit) |
| `docker-compose.yml` | Orquestación de los 3 servicios contra Docker Desktop |
| `.env` | Credenciales de Neon (gitignored, no versionar) |
| `.env.example` | Plantilla de `.env` |

## Prerrequisitos

- Docker Desktop corriendo (BuildKit activo, por defecto).
- Asignar **≥ 8 GB de RAM** a Docker Desktop: el build `native` es intensivo.
- El esquema aplicado en Neon (la migración Flyway es externa al contenedor).

### Aplicar el esquema en Neon (una sola vez)

Con el Flyway CLI en Docker, desde la raíz del repositorio (Git Bash / macOS / Linux):

```bash
set -a; source docker-compose/.env; set +a

docker run --rm \
  -v "$PWD/flyway/sql:/flyway/sql:ro" \
  flyway/flyway:11 \
  -url="$DB_URL" -user="$DB_USER" -password="$DB_PASSWORD" migrate
```

Para el esquema actual (una sola tabla) también sirve `psql "$DB_URL" -U "$DB_USER" -f
flyway/sql/V1__create_fraud_alert.sql`. La app en los contenedores arranca con
`quarkus.flyway.migrate-at-start=false` (perfil `prod`).

## Uso

```bash
cd docker-compose
docker compose up --build -d
```

Tiempos de build aproximados (primera vez):

| Variante | Build | Notas |
|---|---|---|
| `jvm` | ~1-2 min | Descarga dependencias Maven |
| `leyden` | ~2-3 min | Ejecuta `LeydenTrainingIT` y genera `app.aot` |
| `native` | **~10-20 min** | Compilación nativa + descarga de GraalVM |

### Verificar arranque

```bash
# Health de cada variante (root-path incluido en la ruta)
curl http://localhost:8080/api/v1/system/fraud-detector-service/q/health/live   # leyden
curl http://localhost:8081/api/v1/system/fraud-detector-service/q/health/live   # jvm
curl http://localhost:8082/api/v1/system/fraud-detector-service/q/health/live   # native

# Cache Leyden abierto
docker compose logs leyden | grep -i "Opened AOT cache"

# Tiempos de arranque de las 3 variantes
docker compose logs | grep "started in"
```

## Benchmark

```bash
# 1. Tiempos de arranque (buscar "started in")
docker compose logs | grep -iE "started in|Profile activated"

# 2. Consumo de memoria/CPU de las 3 variantes
docker stats --no-stream fraud-detector-leyden fraud-detector-jvm fraud-detector-native

# 3. Tamaño de imágenes
docker images system-fraud-detector-service --format "table {{.Tag}}\t{{.Size}}"

# 4. Latencia de una lectura contra Neon (repetir N veces)
for i in $(seq 1 20); do
  curl -s -o /dev/null -w "%{http_code} %{time_total}s\n" \
    -H "traceparent: 00-12345678901234567890123456789012-1234567890123456-01" \
    "http://localhost:8080/api/v1/system/fraud-detector-service/alerts?page=1&size=10"
done
```

> `GET /alerts` es de solo lectura y seguro para repetir; la latencia incluye el
> viaje a Neon, así que para comparar variantes conviene repetir contra los tres
> puertos y mirar la diferencia relativa. Para evaluar el arranque en frío real,
> reiniciar con `docker compose restart <servicio>` y volver a leer `started in`.

### Resultados medidos (Docker Desktop local, dic-2026)

| Variante | Puerto | Arranque (`started in`) | Memoria en reposo | Tamaño imagen |
|---|---|---|---|---|
| `native` (GraalVM CE 25) | 8082 | 1.7 s | ~15 MiB | 145 MB |
| `leyden` (AOT cache) | 8080 | 6.3 s | ~228 MiB | 790 MB |
| `jvm` (fast-jar) | 8081 | 12.8 s | ~252 MiB | 711 MB |

> El arranque incluye la conexión/validación de metadatos contra Neon.

### Detener

```bash
docker compose down
```

## Notas

- **Flyway**: `application.properties` deja `quarkus.flyway.migrate-at-start=false`; la
  app no migra al arrancar en el contenedor (perfil `prod`). En dev local
  (`application-dev.properties`) sí está activo contra Dev Services.
- **Training sin BD**: `LeydenTrainingIT` solo llama a endpoints que no abren
  conexión (health y validaciones 400), para que el build no dependa de Neon.
- **JDK de Leyden**: el cache AOT es específico de la versión exacta de JDK y exige el
  mismo `lib/modules`; por eso builder y runtime usan la misma imagen
  `eclipse-temurin:25.0.5.1_2-jdk-noble` (Temurin `25.0.5.1+2`). La variante
  `-jre` es un `jlink` con `lib/modules` distinto y Leyden rechaza el cache.
- **GraalVM (Oracle CE)**: se usa `ghcr.io/graalvm/native-image-community:25i6-ol9`
  (GraalVM CE 25.0.5.1 sobre Oracle Linux 9) porque `ghcr.io/graalvm/jdk-community`
  no incluye `native-image` ni `gcc`. El runtime es `ubi9-quarkus-micro-image:2.0`
  (sin shell → sin healthcheck en compose).
- **Health bajo root-path**: `/api/v1/system/fraud-detector-service/q/health/live`.
- **Credenciales**: nunca subir `.env`; está en el `.gitignore` de la raíz.
