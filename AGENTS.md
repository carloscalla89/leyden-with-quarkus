# AGENTS.md — leyden-with-quarkus

## Project overview

Repositorio de benchmarking de un microservicio Quarkus 3.40.2.1 (Java 25) desplegado
en tres modos de arranque sobre la misma base de datos PostgreSQL serverless (Neon):

| Variante | Empaquetado | Imagen Docker |
|---|---|---|
| `leyden` | JVM + Project Leyden AOT cache (`app.aot`) | `system-fraud-detector-service:leyden` |
| `jvm` | JVM clásica `fast-jar` | `system-fraud-detector-service:jvm` |
| `native` | GraalVM Native Image | `system-fraud-detector-service:native` |

Microservicio principal: `system-fraud-detector-service` (detector de fraude
request-driven: evalúa transacciones por HTTP y persiste alertas en PostgreSQL).
También incluye `leyden-with-quarkus`, un microservicio scaffold de ejemplo (slice
`DummyItem`) con las mismas convenciones.

Todo el código sigue las convenciones de las skills `quarkus-clean-architecture`,
`pattern-build-microservice` y `quarkus-unit-test`.

## Repository layout

```
leyden-with-quarkus/
├── AGENTS.md                       # Este archivo
├── docs/                           # Documentación general + diagramas Mermaid
│   ├── README.md
│   ├── architecture-overview.md
│   ├── components-diagram.md
│   └── deployment-diagram.md
├── flyway/                         # Migraciones Flyway compartidas
│   ├── sql/                        # Scripts SQL versionados (V1__*.sql)
│   ├── migrate.sh                  # Aplica/inspecciona migraciones (solo Docker)
│   ├── .env                        # Credenciales Neon (gitignored)
│   └── README.md
├── microservices/
│   ├── system-fraud-detector-service/  # Microservicio principal (30+ clases, Clean Arch)
│   │   ├── src/main/java/com/system/frauddetectorservice/
│   │   ├── src/main/resources/application*.properties
│   │   ├── src/test/java/.../LeydenTrainingIT.java
│   │   └── docker/                 # Dockerfiles originales del módulo
│   └── leyden-with-quarkus/        # Microservicio scaffold de ejemplo
│       ├── AGENTS.md               # Guía específica del scaffold
│       └── src/main/java/com/incoda/leydenwithquarkus/
├── docker-compose/                 # Benchmark local en Docker Desktop
│   ├── Dockerfile.{leyden,jvm,native}
│   ├── Dockerfile.*.dockerignore
│   ├── docker-compose.yml          # 3 servicios: leyden:8080, jvm:8081, native:8082
│   ├── .env                        # Credenciales Neon (gitignored)
│   └── README.md
└── k8s/kind/                       # Despliegue en Kind
    ├── README.md
    ├── resources/                  # namespace, deployments y services
    └── scripts/                    # apply.sh, delete.sh, kind-load.sh, port-forward.sh, metrics.sh
```

## Tools and prerequisites

- Java 25 (Temurin `25.0.5.1+2` en las imágenes; el `JAVA_HOME` local debe ser JDK 25).
- Maven Wrapper (`./mvnw` / `./mvnw.cmd` por microservicio).
- Docker Desktop (BuildKit) para construir imágenes y correr `docker compose`.
- `kind` y `kubectl` con contexto `kind-k8s-demos-cluster` (cluster Kind `k8s-demos-cluster`).
- Credenciales de Neon en `docker-compose/.env` (ver `.env.example`); **no versionar**.

## Commands

```bash
# --- Flyway (desde la raiz o flyway/, solo requiere Docker) ---
./flyway/migrate.sh              # aplica migraciones pendientes contra flyway/.env
./flyway/migrate.sh info         # estado de las migraciones
./flyway/migrate.sh validate     # valida migraciones aplicadas
./flyway/migrate.sh clean        # borra el esquema (pide confirmacion)

# --- Microservicio (desde microservices/system-fraud-detector-service) ---
./mvnw quarkus:dev                              # dev local con Dev Services PostgreSQL
./mvnw verify -DskipITs=false                   # compilar + integration tests
./mvnw verify -Dquarkus.package.jar.aot.enabled=true \
              -DskipITs=false                   # build con AOT cache (Leyden)

# --- Docker Desktop (desde docker-compose/) ---
docker compose build                            # construye las 3 imagenes
docker compose up -d --wait                     # levanta las 3 variantes
docker compose down
docker compose logs | grep "started in"         # tiempos de arranque
docker stats --no-stream fraud-detector-leyden fraud-detector-jvm fraud-detector-native

# --- Kind (desde k8s/kind/scripts/) ---
./apply.sh                                      # carga imagenes, crea secret y aplica
./port-forward.sh                               # localhost:8080/8081/8082
./metrics.sh                                    # requests/limits + kubectl top
./delete.sh                                     # elimina el namespace
```

## Architecture — Clean Architecture por microservicio

Paquete base de `system-fraud-detector-service`: `com.system.frauddetectorservice`.

- **`domain`** — libre de frameworks:
  - `model`: records del dominio (`FraudAlert`, `TransactionEvent`, enums…).
  - `service`: puertos y reglas (`FraudRule`, `FraudRuleEngine`, `FraudAlertRepository`).
  - `dto`: contratos REST (`GenericResponseDto`, `ErrorResponseDto`, etc.).
- **`application`** — casos de uso (`EvaluateTransactionUseCase`, `GetFraudAlertsUseCase`)
  que orquestan el dominio, arman la respuesta y fijan el `statusCode`.
- **`infrastructure`** — adaptadores:
  - `input/rest`: resources JAX-RS (`TransactionEvaluationResource`, `FraudAlertResource`).
  - `output/persistence`: entity JPA + repositorio Panache + adapter.
  - `output/client`: REST Client externo (cuando aplica).
  - `exception`: mappers a `ErrorResponseDto` (validación, `WebApplicationException`, genérico).
  - `filter`: `RequestResponseLoggingFilter` (extrae `traceparent` al MDC y loguea).
  - `config`: configuración de reglas (`FraudRulesConfig`, `FraudRuleProducer`).

`leyden-with-quarkus` replica esta estructura en `com.incoda.leydenwithquarkus`
(ver su `AGENTS.md`).

## Conventions

- **Comentarios y Javadoc en español**; explican el "por qué", no traducen anotaciones.
- **Records** para modelos y DTOs; `class` solo para entidades JPA y excepciones.
- **Inyección por constructor** con campos `final`; beans `@ApplicationScoped`.
- Columnas de BD en `snake_case` con `@Column(name = ...)` explícito.
- Respuesta uniforme `GenericResponseDto` (`data`, `statusCode`, paginación opcional) y
  error único `ErrorResponseDto` (`status`, `message`, `errors`).
- No commitear `target/`, `.env` ni `**/secret-neon.yaml`.

## Configuration

Cada microservicio tiene `src/main/resources/application.properties` (perfil `prod`
por defecto al ejecutar el jar/paquete) y `application-dev.properties` (solo dev).

- **Datasource**: `quarkus.datasource.db-kind=postgresql`; credenciales de producción
  `%prod.` tomadas de `DB_URL`, `DB_USER`, `DB_PASSWORD`.
- **Pool perezoso**: `initial-size=0`, `min-size=0`, `max-size=5` (cold start).
- **Hibernate**: `schema-management.strategy=none` (el esquema lo gestiona Flyway).
- **Flyway**: `quarkus.flyway.migrate-at-start=false` en `prod` (migración externa con
  `flyway/sql/`); en `dev` está activo contra Dev Services. El `maven-resources-plugin`
  copia `flyway/sql/` al classpath en builds locales. Para aplicar migraciones de forma
  independiente (sin Kind ni CI/CD) existe `flyway/migrate.sh` (solo Docker, credenciales
  en `flyway/.env`; subcomandos `migrate`, `info`, `validate`, `clean`).
- **HTTP root-path**: `/api/v1/system/fraud-detector-service` (el health queda bajo
  `<root-path>/q/health/live` y `/ready`).
- **OpenTelemetry**: exportador OTLP desactivado en dev/prod de contenedores; endpoint
  externalizado con `OTEL_EXPORTER_OTLP_TRACES_ENDPOINT`.

## Security

Sin seguridad (`none`): no hay `smallrye-jwt`, dependencias ni propiedades de auth.
Todos los endpoints son públicos. Si se agrega seguridad, usar la skill
`security-smallrye-jwt`.

## Tracing and request logging

- Toda petición debería llevar el header W3C `traceparent`
  (`00-<trace-id>-<parent-id>-<flags>`).
- `RequestResponseLoggingFilter` extrae el `traceId` al MDC y loguea `[START]`/`[END]`
  con método, path y status; el formato de log incluye `traceId`.

## Deployment variants

| Variante | Dockerfile | Builder | Runtime | Notas |
|---|---|---|---|---|
| `jvm` | `docker-compose/Dockerfile.jvm` | `maven:3.9.11-eclipse-temurin-25` | `ubi9/openjdk-25-runtime:1.24` + `run-java.sh` | fast-jar |
| `leyden` | `docker-compose/Dockerfile.leyden` | `eclipse-temurin:25.0.5.1_2-jdk-noble` + `mvnw` | misma imagen JDK | AOT cache; builder y runtime deben compartir JDK y `lib/modules` |
| `native` | `docker-compose/Dockerfile.native` | `ghcr.io/graalvm/native-image-community:25i6-ol9` | `ubi9-quarkus-micro-image:2.0` | sin shell en runtime |

Medido en Docker Desktop local (dic-2026):

| Variante | Arranque | Memoria en reposo | Imagen |
|---|---|---|---|
| `native` | 1.7 s | ~15 MiB | 145 MB |
| `leyden` | 6.3 s | ~228 MiB | 790 MB |
| `jvm` | 12.8 s | ~252 MiB | 711 MB |

## Kubernetes (Kind)

- Cluster `k8s-demos-cluster`, contexto `kind-k8s-demos-cluster`.
- Namespace `leyden-bench-apps`, **sin service mesh** (sin labels de Istio → sin sidecars).
- 3 Deployments y 3 Services `ClusterIP`; probes HTTP a `/q/health/{live,ready}`;
  recursos por variante en `k8s/kind/resources/`.
- El Secret `neon-postgres` lo genera `k8s/kind/scripts/apply.sh` desde
  `docker-compose/.env` y lo borra al terminar; nunca se versiona.
- Scripts en `k8s/kind/scripts/` (`apply.sh`, `delete.sh`, `kind-load.sh`,
  `port-forward.sh`, `metrics.sh`).

## Documentation and git workflow

- Documentación general y diagramas Mermaid en `docs/` (ver `docs/README.md`).
- Cada cambio aplicado en el repositorio se cierra con un **commit descriptivo**; el
  `git push` se hace manualmente cuando se solicite.
