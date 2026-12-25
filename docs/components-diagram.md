# Diagrama de componentes

Relación entre el cliente, los microservicios, la persistencia y la observabilidad.
Diagrama en Mermaid (se renderiza en GitHub).

```mermaid
flowchart LR
    client["Cliente HTTP<br/>Postman / curl"]

    subgraph runtime["Runtime: Docker Desktop o Kind (namespace leyden-bench-apps)"]
        subgraph fraudSvc["system-fraud-detector-service"]
            filters["Filtros<br/>traceparent · logging"]
            rest["REST Resources<br/>/transactions · /alerts"]
            uc["Casos de uso<br/>application"]
            domain["Dominio<br/>model · service · dto"]
            persist["Adaptador de persistencia<br/>Panache / Hibernate ORM"]
            filters --> rest --> uc --> domain --> persist
        end

        subgraph leydenSvc["leyden-with-quarkus"]
            leydenRest["REST Resources<br/>slice DummyItem"]
        end
    end

    flyway["flyway/sql<br/>migraciones externas"]
    neon[("Neon PostgreSQL<br/>serverless")]
    otel["Collector OpenTelemetry<br/>(opcional)"]

    client -->|"HTTP + traceparent"| filters
    client -->|"HTTP + traceparent"| leydenRest
    persist -->|"JDBC · pool perezoso"| neon
    flyway -.->|"aplica migraciones"| neon
    rest -.->|"OTLP (opcional)"| otel
    leydenRest -.->|"OTLP (opcional)"| otel
```

## Componentes involucrados

| Componente | Rol |
|---|---|
| Cliente HTTP | Envía peticiones con header `traceparent` (Postman, curl, port-forward). |
| Filtros JAX-RS | Validan/extraen `traceparent`, llenan el MDC y registran inicio/fin de petición. |
| REST Resources | Adaptador de entrada: reciben DTOs y devuelven `GenericResponseDto`/`ErrorResponseDto`. |
| Casos de uso | Orquestan la lógica de aplicación y traducen dominio ↔ DTO. |
| Dominio | Modelos, contratos de repositorio y reglas de negocio, sin frameworks. |
| Persistencia | Adaptador de salida con Hibernate ORM Panache y el pool JDBC. |
| `flyway/sql` | Migraciones SQL versionadas que se aplican externamente (no al arranque en `prod`). |
| Neon PostgreSQL | Base de datos serverless compartida por las variantes desplegadas. |
| OpenTelemetry | Trazas/metricas opcionales; el exportador está desactivado por defecto en dev/prod de los contenedores. |
| `leyden-with-quarkus` | Microservicio scaffold de ejemplo (DummyItem), con las mismas convenciones. |
