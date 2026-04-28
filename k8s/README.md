# Kubernetes (Minikube) deployment

All manifests for the food-delivery system on a local Minikube cluster. Mirrors the Docker Compose stack but runs in Kubernetes — uses the same images, configs, and DB layout.

## Prerequisites

- Docker Desktop running
- Minikube + kubectl installed (`brew install minikube kubectl`)
- A Minikube cluster started:
  ```bash
  minikube start --cpus=4 --memory=6g --driver=docker
  ```

## One-shot bootstrap

```bash
cd food-delivery-infra/k8s
./build.sh   # builds all 7 service images directly into Minikube's Docker daemon
./apply.sh   # applies every manifest, waits for rollouts, prints URLs
```

`apply.sh` finishes with the gateway and Jaeger NodePort URLs, e.g.:

```
Gateway URL:  http://192.168.49.2:30080
Jaeger UI:    http://192.168.49.2:30686
```

On macOS the Docker driver requires `minikube tunnel` or `minikube service ... --url` to reach NodePorts (apply.sh already runs the latter).

## Seed the in-cluster databases

CSV-driven seeds ship in each image. Run them once:

```bash
for svc in customer-service restaurant-service order-service payment-service delivery-service; do
  kubectl -n food-delivery exec deploy/$svc -- npm run seed
done
```

(`notification-service` has no seed by design.)

## Verify

```bash
kubectl -n food-delivery get pods,svc

# Health through the NodePort gateway
GATEWAY=$(minikube service api-gateway -n food-delivery --url)
curl -s "$GATEWAY/health"
curl -s "$GATEWAY/v1/customers?page=1&limit=3" | jq

# Place an order end-to-end (uses seeded item_id=1 priced ₹157.30)
curl -s -X POST "$GATEWAY/v1/orders" \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: k8s-demo-$(date +%s)" \
  -d '{"customer_id":1,"restaurant_id":1,"address_id":1,"items":[{"item_id":1,"quantity":2}],"total_from_client":360.33}' | jq
```

## Tear down

```bash
kubectl delete namespace food-delivery   # removes everything
# OR keep manifests, blow away the cluster:
minikube delete
```

## File map

| File | What |
|---|---|
| `00-namespace.yaml` | `food-delivery` namespace |
| `01-config.yaml` | Shared ConfigMap (service URLs, OTel endpoint, DB host/port) |
| `02-secret.yaml` | DB credentials (`DB_USER`, `DB_PASSWORD`) |
| `10-mongo.yaml` | Mongo StatefulSet + headless Service + 1 Gi PVC |
| `11-postgres.yaml` | Postgres StatefulSet + headless Service + 1 Gi PVC + init ConfigMap (creates `order_db`, `payment_db`) |
| `12-jaeger.yaml` | Jaeger all-in-one (UI on NodePort 30686, OTLP HTTP on 4318) |
| `30..35-*.yaml` | One Deployment + ClusterIP Service per business service |
| `36-api-gateway.yaml` | Deployment + Service (NodePort 30080) |
| `build.sh` | Builds all 7 images into Minikube's Docker daemon |
| `apply.sh` | Applies manifests in order, waits for rollout, prints URLs |

## How this maps to rubric §5

- **Deployment with readiness/liveness probes and resource limits** → every workload has both probes (`/health` HTTP for Node services, `pg_isready` / `mongosh ping` for DBs) plus `requests` and `limits`.
- **Service (ClusterIP and NodePort/Ingress)** → 6 internal services are ClusterIP, `api-gateway` and `jaeger` are NodePort.
- **ConfigMap and Secret** → `fds-config` (URLs, OTel endpoint) and `fds-secret` (DB creds).
- **PersistentVolumeClaims** → 1 Gi each for Mongo and Postgres via StatefulSet `volumeClaimTemplates`.
