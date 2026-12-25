# Visión general de la arquitectura

## 1. Propósito del repositorio

Repositorio de benchmarking y demostración de un microservicio Quarkus 3.40.x
(Java 25) desplegado de **tres formas distintas** sobre el mismo código y la misma
base de datos PostgreSQL serverless (Neon):

| Variante | Empaquetado | Objetivo |
|---|---|---|
| `jvm` | JVM clásica (`fast-jar`) | Línea base de arranque y consumo |
| `leyden` | JVM + **Project Leyden AOT cache** (`app.aot`) | Reducir arranque conservando la JVM completa |
| `native` | **GraalVM Native Image** | Arranque y memoria mínimos |

El microservicio principal es `system-fraud-detector-service`. El repositorio también
incluye `leyden-with-quarkus`, un microservicio scaffold de ejemplo (slice `DummyItem`)
que sigue las mismas convenciones.

## 2. Estructura del repositorio

```
leyden-with-quarkus/
├── AGENTS.md                    # Guía general del repositorio
├── docs/                        # Esta documentación (Mermaid)
├── flyway/sql/                  # Migraciones Flyway compartidas (fuera de los microservicios)
├── microservices/
│   ├── system-fraud-detector-service/   # Microservicio principal del benchmark
│   └── leyden-with-quarkus/             # Microservicio scaffold de ejemplo
├── docker-compose/              # Benchmark local: Dockerfiles + compose (3 variantes)
└── k8s/kind/                    # Despliegue en cluster Kind
    ├── resources/               # Namespace, Deployments, Services
    └── scripts/                 # load, apply, delete, port-forward, metrics
```

## 3. Microservicios

### `system-fraud-detector-service`

Microservicio **request-driven** (sin Kafka ni streaming): recibe transacciones por
HTTP, las evalúa contra un motor de reglas de fraude y persiste las alertas
resultantes en PostgreSQL (Neon).

- Base path: `/api/v1/system/fraud-detector-service`
- API REST:
  - `POST /transactions/evaluate` — evalúa una transacción y devuelve alertas (200/201).
  - `GET /alerts` — listado paginado y filtrable por estado/cuenta.
  - `GET /alerts/{id}` — detalle de una alerta.
  - `PATCH /alerts/{id}/status` — ciclo de vida (`OPEN`, `ACKNOWLEDGED`, `DISMISSED`).
  - Health: `/q/health/live` y `/q/health/ready` (bajo el root-path).
- Integraciones: PostgreSQL (Hibernate ORM Panache + JDBC), OpenTelemetry, SmallRye Health.
- Las reglas de negocio viven en `domain/service/rules` y se configuran en
  `application.properties`; ver el README del microservicio para el detalle.

### `leyden-with-quarkus`

Microservicio scaffold generado con las convenciones del proyecto (Clean Architecture,
respuesta genérica, mappers de error, trazabilidad). Expone un slice de ejemplo
`DummyItem` bajo `/incoda/api/v1/leyden-with-quarkus`. No participa en el benchmark
de variantes de arranque.

## 4. Arquitectura interna (Clean Architecture)

Ambos microservicios siguen la misma organización en tres capas:

| Capa | Paquete | Responsabilidad |
|---|---|---|
| Dominio | `domain/model`, `domain/service`, `domain/dto` | Modelo y reglas/contratos sin dependencias de frameworks |
| Aplicación | `application` | Casos de uso; orquestan dominio y puertos; construyen `GenericResponseDto` |
| Infraestructura | `infrastructure` | Adaptadores: REST (`input/rest`), persistencia (`output/persistence`), clientes externos, mappers de excepción y filtros |

Flujo típico de una petición:

1. Un filtro JAX-RS valida/extrae el header W3C `traceparent` y lo publica en el MDC.
2. El resource REST recibe el DTO y delega en un caso de uso.
3. El caso de uso invoca el motor de reglas del dominio y persiste mediante el puerto
   de repositorio.
4. El adaptador de persistencia (Panache/JPA) escribe/lée en PostgreSQL.
5. El resource responde con `GenericResponseDto` (éxito) o un mapper devuelve
   `ErrorResponseDto` (error).

## 5. Persistencia y migraciones

- Motor: **PostgreSQL serverless (Neon)**, configurado por variables de entorno
  `DB_URL`, `DB_USER` y `DB_PASSWORD`.
- Hibernate ORM con `schema-management.strategy=none`: el esquema lo gestiona Flyway.
- **Migraciones externas**: los scripts SQL viven en `flyway/sql/` (raíz del repo) y
  se aplican fuera del arranque de la app en perfil `prod` mediante
  `flyway/migrate.sh`, un script autónomo que ejecuta la imagen oficial
  `flyway/flyway:11` con Docker y toma las credenciales de `flyway/.env`
  (`DB_URL`, `DB_USER`, `DB_PASSWORD`). Subcomandos: `migrate`, `info`, `validate`,
  `clean`; ver `flyway/README.md`. El `maven-resources-plugin` de cada microservicio
  copia `flyway/sql/` al classpath para builds locales, y en `dev` local Flyway puede
  aplicarlas contra Dev Services.
- Pool perezoso (`initial-size=0`, `min-size=0`, `max-size=5`) para no abrir conexiones
  en el arranque.

## 6. Observabilidad y trazabilidad

- Propaga el header W3C `traceparent` de extremo a extremo y lo registra en el MDC
  (`trace_id`/`span_id`); el formato de log lo incluye en cada línea.
- OpenTelemetry activo; en `dev` y en el perfil `prod` de los contenedores el exportador
  OTLP está desactivado (`quarkus.otel.traces.exporter=none`). El endpoint se
  externaliza con `OTEL_EXPORTER_OTLP_TRACES_ENDPOINT`.
- SmallRye Health expone `/q/health/live` y `/q/health/ready` bajo el root-path.

## 7. Variantes de empaquetado

Cada variante tiene su Dockerfile en `docker-compose/`:

| Variante | Builder | Runtime | Notas |
|---|---|---|---|
| `jvm` | `maven:3.9.11-eclipse-temurin-25` | `ubi9/openjdk-25-runtime:1.24` + `run-java.sh` | `fast-jar` clásico |
| `leyden` | `eclipse-temurin:25.0.5.1_2-jdk-noble` + Maven Wrapper | misma imagen JDK | Genera `app.aot` entrenando con `LeydenTrainingIT`; exige JDK y `lib/modules` idénticos |
| `native` | `ghcr.io/graalvm/native-image-community:25i6-ol9` | `ubi9-quarkus-micro-image:2.0` | `native-image` de GraalVM Community; runtime sin shell |

## 8. Despliegue

### Docker Desktop (`docker-compose/`)

Un `docker-compose.yml` levanta las 3 variantes a la vez contra Neon:

| Servicio | Puerto host |
|---|---|
| `leyden` | 8080 |
| `jvm` | 8081 |
| `native` | 8082 |

Credenciales en `docker-compose/.env` (ignorado por git).

### Kind (`k8s/kind/`)

Los mismos manifiestos se despliegan en el cluster Kind `k8s-demos-cluster`:

- Namespace `leyden-bench-apps`, **sin service mesh** (sin labels de Istio).
- 3 Deployments (`fraud-detector-{leyden,jvm,native}`), 3 Services `ClusterIP` y el
  Secret `neon-postgres` generado dinámicamente desde `docker-compose/.env`.
- Acceso local vía `scripts/port-forward.sh` (8080/8081/8082).
- `scripts/metrics.sh` muestra requests/limits y uso real (`kubectl top`).

Ver [deployment-diagram.md](deployment-diagram.md) y [components-diagram.md](components-diagram.md).
