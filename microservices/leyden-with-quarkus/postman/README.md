# Postman — leyden-with-quarkus

## Importar

1. Importar `leyden-with-quarkus.postman_collection.json`.
2. Importar `leyden-with-quarkus-incoda-env.postman_environment.json` y seleccionar el
   entorno **leyden-with-quarkus-incoda-env**.
3. Levantar el servicio con `./mvnw quarkus:dev` (Dev Services arranca PostgreSQL en el
   puerto 5433 y Flyway aplica `V1__create_dummy_item.sql`).
4. Ejecutar la colección con el Collection Runner, en orden (Happy paths → Validaciones →
   Paginacion → Trazabilidad).

## Base URL

`baseUrl = http://localhost:8080/incoda/api/v1/leyden-with-quarkus`

Las peticiones usan rutas relativas a ese root path (`/dummy-items`, `/dummy-items/{id}`).

## Formato de respuesta

- Éxito: `GenericResponseDto` → `{ "data": ..., "statusCode": ... }`.
  Las consultas paginadas agregan `currentPage`, `totalPages` y `totalElements`; las
  respuestas individuales y de creación **no** los incluyen (`@JsonInclude(NON_NULL)`).
- Error: `ErrorResponseDto` → `{ "timestamp", "status", "error", "message", "path", "errors": [] }`.

## Paginación

| Parámetro | Regla |
|---|---|
| `page` | 1-based, mínimo 1 (por defecto 1) |
| `size` | 1..100 (por defecto 10) |
| Fuera de rango | `400` con `ErrorResponseDto` |
| Más allá del final | `200` con `data: []` |

## Trazabilidad (`traceparent`)

Todas las rutas exigen el header W3C `traceparent`:
`00-<trace-id 32 hex minúsculas>-<parent-id 16 hex minúsculas>-<flags>`.
Falta o es inválido → `400` con `ErrorResponseDto`.

El script pre-request de la colección genera un `traceparent` nuevo por petición y lo
imprime en la consola de Postman (`traceparent generado -> trace_id=...`). Para
correlacionar una petición con el log del servicio, buscar ese `trace_id` en las líneas
`[START] - REQUEST` y `[END] - RESPONSE`: comparten el mismo `trace_id`, mientras que el
`span_id` del log difiere del `parent_id` recibido.

Las peticiones de la carpeta **Trazabilidad** sobrescriben o eliminan el header a
propósito (mayúsculas, `trace-id` en ceros, versión `ff`, sin header).

## Variables

| Variable | Ámbito | Uso |
|---|---|---|
| `baseUrl` | entorno y colección | URL base con el root path completo |
| `traceparent` | colección | Valor por defecto válido; el script lo regenera en cada petición |
| `itemId` | colección | Lo guarda la petición *Crear DummyItem* para encadenar los `GET` |

`itemId` y `traceparent` viven solo en la colección: una variable de entorno vacía con el
mismo nombre tendría más precedencia y rompería el encadenado.
