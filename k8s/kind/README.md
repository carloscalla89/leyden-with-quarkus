# Despliegue en Kind — leyden-bench-apps

Despliega las 3 variantes de `system-fraud-detector-service` en el cluster Kind
`k8s-demos-cluster` dentro del namespace `leyden-bench-apps`, **sin service mesh**
(el namespace no lleva `istio-injection` ni `istio.io/rev`, así que Istio no inyecta
sidecars).

| Deployment | Imagen | Puerto service | Recursos |
|---|---|---|---|
| `fraud-detector-leyden` | `system-fraud-detector-service:leyden` | 8080 | 200m/1 CPU, 300Mi/700Mi |
| `fraud-detector-jvm` | `system-fraud-detector-service:jvm` | 8080 | 200m/1 CPU, 300Mi/800Mi |
| `fraud-detector-native` | `system-fraud-detector-service:native` | 8080 | 100m/500m CPU, 100Mi/200Mi |

Los 3 leen `DB_URL`, `DB_USER` y `DB_PASSWORD` del Secret `neon-postgres`.

## Estructura

```
k8s/kind/
├── README.md
├── resources/                     # Manifiestos Kubernetes
│   ├── namespace.yaml             # Namespace leyden-bench-apps (sin labels de mesh)
│   ├── deployment-leyden.yaml     # Deploy AOT cache
│   ├── deployment-jvm.yaml        # Deploy fast-jar
│   ├── deployment-native.yaml     # Deploy native
│   ├── service-leyden.yaml        # Service ClusterIP :8080
│   ├── service-jvm.yaml           # Service ClusterIP :8080
│   └── service-native.yaml        # Service ClusterIP :8080
└── scripts/                       # Scripts de despliegue y operacion
    ├── kind-load.sh               # kind load docker-image de las 3 imagenes
    ├── apply.sh                   # Carga imagenes + secret + manifests + espera rollout
    ├── delete.sh                  # Elimina el namespace completo
    ├── port-forward.sh            # Expone los 3 services en localhost:8080/8081/8082
    └── metrics.sh                 # Memoria/CPU asignada y en uso de los pods
```

`resources/secret-neon.yaml` **no se versiona**: `scripts/apply.sh` lo genera desde
`docker-compose/.env` y lo borra al terminar (está en `.gitignore`).

## Prerrequisitos

- Cluster Kind `k8s-demos-cluster` levantado y contexto `kind-k8s-demos-cluster`.
- `kind` y `kubectl` en el PATH.
- Las 3 imagenes construidas en Docker local:

```bash
cd docker-compose
docker compose build
```

- `docker-compose/.env` con las credenciales de Neon (ver `.env.example`).

Si usas otro nombre de cluster o contexto, sobreescribe las variables:

```bash
KIND_CLUSTER=otro-cluster KUBE_CONTEXT=kind-otro-cluster ./apply.sh
```

## Desplegar

```bash
cd k8s/kind/scripts
./apply.sh
```

`apply.sh`:
1. Carga las 3 imagenes en Kind (`kind load docker-image`).
2. Crea/actualiza el namespace `leyden-bench-apps`.
3. Crea el Secret `neon-postgres` desde `docker-compose/.env`.
4. Aplica los 3 Deployments y los 3 Services desde `../resources/`.
5. Espera el rollout de cada Deployment y muestra pods/services.

Para actualizar tras reconstruir una imagen (`docker compose build`), vuelve a
ejecutar `./apply.sh` (recarga imagenes y aplica). Si reutilizas el mismo tag,
fuerza el reinicio con:

```bash
kubectl -n leyden-bench-apps rollout restart deployment/fraud-detector-leyden
```

## Ver logs y estado

```bash
kubectl -n leyden-bench-apps get pods,services -o wide
kubectl -n leyden-bench-apps get pods --show-labels

# Arranque (tiempos comparables al benchmark de docker-compose)
kubectl -n leyden-bench-apps logs deployment/fraud-detector-leyden | grep "started in"
kubectl -n leyden-bench-apps logs deployment/fraud-detector-jvm    | grep "started in"
kubectl -n leyden-bench-apps logs deployment/fraud-detector-native | grep "started in"
```

## Métricas

```bash
cd k8s/kind/scripts
./metrics.sh
```

Muestra:
- **Asignación**: CPU/memoria `requests` y `limits` de cada pod (leídos del Deployment).
- **Uso en vivo**: CPU/memoria reales por pod vía `kubectl top pods` (requiere
  `metrics-server` en el cluster). Si falta, el script imprime cómo instalarlo en Kind.

Instalación de `metrics-server` en Kind (solo una vez):

```bash
kubectl apply -f https://github.com/kubernetes-sigs/metrics-server/releases/latest/download/components.yaml
kubectl -n kube-system patch deployment metrics-server --type='json' \
  -p='[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'
```

## Acceso local

Cierra antes los contenedores de `docker-compose` si ocupan los puertos 8080-8082:

```bash
cd docker-compose && docker compose down
```

Luego:

```bash
cd k8s/kind/scripts
./port-forward.sh
```

- Leyden: `http://localhost:8080/api/v1/system/fraud-detector-service/...`
- JVM: `http://localhost:8081/api/v1/system/fraud-detector-service/...`
- Native: `http://localhost:8082/api/v1/system/fraud-detector-service/...`

Health: `GET /api/v1/system/fraud-detector-service/q/health/live` (y `/ready`).

## Eliminar

```bash
cd k8s/kind/scripts
./delete.sh
```

## Notas

- **Service mesh**: el namespace no tiene labels `istio-injection=enabled` ni
  `istio.io/rev`, y los pods no llevan `sidecar.istio.io/inject=true`; Istio no
  inyecta sidecar. Verifícalo con
  `kubectl -n leyden-bench-apps get pods -o jsonpath='{range .items[*]}{.metadata.name}{" containers="}{.spec.containers[*].name}{"\n"}{end}'`
  (solo debe aparecer `fraud-detector`).
- **Health bajo root-path**: `/api/v1/system/fraud-detector-service/q/health/{live,ready}`.
- **Flyway**: no migra al arrancar (perfil `prod`); el esquema ya está en Neon.
- **Secret**: nunca subir `secret-neon.yaml` ni `.env`.
