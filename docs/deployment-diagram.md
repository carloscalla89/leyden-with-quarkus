# Diagramas de despliegue

## Docker Desktop (`docker-compose/`)

```mermaid
flowchart LR
    subgraph desktop["Docker Desktop"]
        subgraph compose["docker-compose (red bridge)"]
            leyden["fraud-detector-leyden<br/>localhost:8080 · AOT cache"]
            jvm["fraud-detector-jvm<br/>localhost:8081 · fast-jar"]
            native["fraud-detector-native<br/>localhost:8082 · GraalVM native"]
        end
    end

    env["docker-compose/.env<br/>DB_URL · DB_USER · DB_PASSWORD"]
    neon[("Neon PostgreSQL<br/>serverless")]

    env -.-> leyden
    env -.-> jvm
    env -.-> native
    leyden --> neon
    jvm --> neon
    native --> neon
```

## Kind (`k8s/kind/`)

```mermaid
flowchart LR
    dev["Desarrollador<br/>kubectl port-forward / metrics.sh"]

    subgraph kind["Cluster Kind k8s-demos-cluster"]
        subgraph ns["Namespace leyden-bench-apps · sin service mesh"]
            svcL["Service fraud-detector-leyden :8080"]
            svcJ["Service fraud-detector-jvm :8080"]
            svcN["Service fraud-detector-native :8080"]
            depL["Pod fraud-detector-leyden"]
            depJ["Pod fraud-detector-jvm"]
            depN["Pod fraud-detector-native"]
            secret["Secret neon-postgres"]
            svcL --> depL
            svcJ --> depJ
            svcN --> depN
            secret -.-> depL
            secret -.-> depJ
            secret -.-> depN
        end
        imgstore["Imágenes cargadas en nodos<br/>(containerd)"]
    end

    envfile["docker-compose/.env"] -.->|"apply.sh genera y aplica"| secret
    neon[("Neon PostgreSQL<br/>serverless")]
    images["Imágenes locales<br/>system-fraud-detector-service:*"]

    dev -->|"8080"| svcL
    dev -->|"8081"| svcJ
    dev -->|"8082"| svcN
    images -->|"kind load docker-image"| imgstore
    depL --> neon
    depJ --> neon
    depN --> neon
```

## Resultados del benchmark (Docker Desktop local, dic-2026)

| Variante | Puerto host (compose) | Arranque (`started in`) | Memoria en reposo | Tamaño imagen |
|---|---|---|---|---|
| `native` (GraalVM CE 25) | 8082 | 1.7 s | ~15 MiB | 145 MB |
| `leyden` (AOT cache) | 8080 | 6.3 s | ~228 MiB | 790 MB |
| `jvm` (fast-jar) | 8081 | 12.8 s | ~252 MiB | 711 MB |

## Notas operativas

- **Namespace sin service mesh**: `leyden-bench-apps` no lleva labels de Istio, así que
  no se inyectan sidecars; los pods solo contienen el contenedor `fraud-detector`.
- **Secret**: `k8s/kind/scripts/apply.sh` lo genera desde `docker-compose/.env` y lo
  borra del disco al terminar (no se versiona).
- **Scripts**: `apply.sh` (despliegue), `delete.sh`, `port-forward.sh` (acceso local) y
  `metrics.sh` (requests/limits y uso real), en `k8s/kind/scripts/`.
- **Recursos** por pod en Kind: `leyden` 200m/1 CPU y 300Mi/700Mi; `jvm` 200m/1 CPU y
  300Mi/800Mi; `native` 100m/500m CPU y 100Mi/200Mi.
