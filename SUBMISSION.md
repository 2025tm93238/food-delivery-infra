# Online Food Delivery — Microservices Architecture

**Submission Document — BITS Pilani, Scalable Services Assignment (Problem Statement 2)**

---

## 1. Group Details

**Group Number:** Group 11, Section 1
**Application Name:** Online Food Delivery
**Submission Date:** 3 May 2026

### Members & Contribution

| # | Name | BITS ID | Email | Contribution % | Areas owned |
|---|---|---|---|---|---|
| 1 | AMRUTA ANIRUDH KASHIKAR | 2024tm93570 | 2024tm93570@wilp.bits-pilani.ac.in | 20% | customer-service, restaurant-service, per-service ER diagrams, seed scripts |
| 2 | REUBEN GEORGE PHYLIMON | 2024tm93701 | 2024tm93701@wilp.bits-pilani.ac.in | 20% | order-service, business-rule validation, pricing & status state machines |
| 3 | NISHA RAY | 2025tm93128 | 2025tm93128@wilp.bits-pilani.ac.in | 20% | payment-service, idempotency-key middleware, delivery-service driver assignment |
| 4 | PALLE ANUSHA | 2025tm93199 | 2025tm93199@wilp.bits-pilani.ac.in | 20% | api-gateway, notification-service, Postman collection + end-to-end tests |
| 5 | JAMPANI TEJA ANIL KUMAR | 2025tm93238 | 2025tm93238@wilp.bits-pilani.ac.in | 20% | Docker Compose, Minikube manifests, Prometheus + Grafana + Jaeger observability, PII masking |

**Total: 100%**

---
<br><br><br><br><br><br><br><br><br><br>


## 2. Application Description

The Online Food Delivery system is a **microservices-based backend** that lets a customer browse restaurants, place orders, pay for them, and track delivery. The original monolithic schema (10 base tables) was decomposed into **7 independent services** following the database-per-service pattern, with no cross-service joins or shared tables.

### Capabilities
- Customer & address CRUD (`customer-service`)
- Restaurant + menu listings, pricing & availability (`restaurant-service`)
- Order lifecycle: create → confirm → preparing → ready → dispatched → delivered (`order-service`)
- Payments with idempotent charge / refund (`payment-service`)
- Driver assignment + delivery state machine (`delivery-service`)
- Email/SMS notifications mock (`notification-service`)
- Single edge entry point (`api-gateway`)

### Key business rules enforced
- Reject orders if restaurant is closed (`is_open = false`) or any item is unavailable (`is_available = false`).
- Limit orders to **20 line items** with quantity **≤ 5 per item**, no duplicate `item_id`.
- Pricing: `total = subtotal + 5% tax + ₹30 delivery_fee`. Reject if client total mismatches.
- Cash on Delivery → `payment_status = PENDING`; Card / UPI / Wallet → `SUCCESS` or `FAILED`.
- Delivery only assigned if address city matches restaurant city.
- `Idempotency-Key` header **mandatory** on `POST /v1/payments/charge`.

---

## 3. System Architecture

### 3.1 Service map

```
                        ┌────────────────────┐
                        │   API Gateway      │ :3000
                        │  (single entry)    │
                        └─────────┬──────────┘
                                  │  http-proxy-middleware
   ┌──────────────┬──────────────┼──────────────┬──────────────┬──────────────┐
   ▼              ▼              ▼              ▼              ▼              ▼
┌─────────┐  ┌────────────┐  ┌─────────┐  ┌──────────┐  ┌──────────┐  ┌──────────────┐
│Customer │  │Restaurant  │  │ Order   │  │ Payment  │  │ Delivery │  │ Notification │
│  :3001  │  │   :3002    │  │  :3003  │  │  :3004   │  │  :3005   │  │    :3006     │
│ Mongo   │  │  Mongo     │  │ Postgres│  │ Postgres │  │  Mongo   │  │   Mongo      │
└─────────┘  └────────────┘  └─────────┘  └──────────┘  └──────────┘  └──────────────┘
```

### 3.2 Bounded contexts (DDD context map)

| Context | Owns | Reads from | Pattern |
|---|---|---|---|
| Customer | customers, addresses | — | Source of truth |
| Restaurant | restaurants, menu_items | — | Source of truth |
| Order | orders, order_items | Customer, Restaurant | Conformist |
| Payment | payments, idempotency_keys | Order (PATCH back) | Customer/Supplier |
| Delivery | drivers, deliveries | Order, Restaurant | Conformist |
| Notification | notifications | Order, Payment | Published Language |

Replicated read models (write-once, never refreshed): `orders.restaurant_name`, `orders.address_city`, `order_items.price` — captured at order-create time so each service can render historical orders without cross-service calls.

### 3.3 Place-order sequence

```
Client → Gateway → Order ─┐
                          ├─→ Customer (validate customer + address)
                          ├─→ Restaurant (validate restaurant + items)
                          │   compute total, save Order (Postgres)
                          └─→ Notification (fire-and-forget)
Client → Gateway → Payment (Idempotency-Key)
                  Payment ─→ Order (PATCH payment_status)
                          ─→ Notification
Client → Gateway → Delivery (assign)
                  Delivery ─→ Order (read address_city)
                           ─→ Restaurant (city match)
```

![System architecture](screenshots/01-architecture-diagram.png)


---

## 4. GitHub Repository Links

Each microservice lives in its own repository.

| # | Service | Repository |
|---|---|---|
| 1 | api-gateway | https://github.com/2025tm93238/food-delivery-api-gateway |
| 2 | customer-service | https://github.com/2025tm93238/food-delivery-customer-service |
| 3 | restaurant-service | https://github.com/2025tm93238/food-delivery-restaurant-service.git |
| 4 | order-service | https://github.com/2025tm93238/food-delivery-order-service |
| 5 | payment-service | https://github.com/2025tm93238/food-delivery-payment-service |
| 6 | delivery-service | https://github.com/2025tm93238/food-delivery-delivery-service |
| 7 | notification-service | https://github.com/2025tm93238/food-delivery-notification-service |
| — | infrastructure (compose + k8s + dashboards) | https://github.com/2025tm93238/food-delivery-infra |

---

## 5. Microservices Implementation

### 5.1 Service inventory

| # | Service | Tech | Port | Database | Repo |
|---|---|---|---|---|---|
| 1 | api-gateway | Node 20 + Express + http-proxy-middleware | 3000 | — | (link above) |
| 2 | customer-service | Node 20 + Express + Mongoose | 3001 | MongoDB `customer_db` | (link above) |
| 3 | restaurant-service | Node 20 + Express + Mongoose | 3002 | MongoDB `restaurant_db` | (link above) |
| 4 | order-service | Node 20 + Express + Sequelize | 3003 | PostgreSQL `order_db` | (link above) |
| 5 | payment-service | Node 20 + Express + Sequelize | 3004 | PostgreSQL `payment_db` | (link above) |
| 6 | delivery-service | Node 20 + Express + Mongoose | 3005 | MongoDB `delivery_db` | (link above) |
| 7 | notification-service | Node 20 + Express + Mongoose | 3006 | MongoDB `notification_db` | (link above) |

### 5.2 Cross-cutting conventions (every service)

- Success envelope: `{ data, correlationId }`
- Error envelope: `{ code, message, correlationId }`
- `X-Correlation-Id` header propagated end-to-end (auto-generated at gateway)
- All routes versioned `/v1/...`
- List endpoints support `?page=1&limit=10` pagination (max limit 100) and field filters
- Joi validation with `{ abortEarly: false, stripUnknown: true }`
- OpenAPI 3.0 spec served at `/openapi.json`, Swagger UI at `/docs`

### 5.3 Evidence

![GitHub repos](screenshots/16-github-repos.png)


![VS Code workspace](screenshots/17-vscode-services.png)


![Swagger UI](screenshots/18-swagger-ui.png)

### 5.4 CRUD evidence per service

Each service exposes full Create / Read / Update / Delete operations under `/v1/...`, validated via the Postman collection at `food-delivery-infra/postman/`. The screenshots below show a Postman folder run per service — every request returns its expected status code (`200`/`201`/`204`).

#### customer-service — `/v1/customers` + `/v1/addresses`
Create customer, list (paginated), get by id, update, create address, delete address — full CRUD on both entities.

![Customer CRUD](screenshots/25-crud-customer.png)

#### restaurant-service — `/v1/restaurants` + `/v1/menu`
Create restaurant, list, toggle `is_open`, create menu item, list menu, PATCH price + availability.

![Restaurant CRUD](screenshots/26-crud-restaurant.png)

#### order-service — `/v1/orders`
Create order with full validation (customer, address, restaurant, items, pricing), list with filters (`?customer_id=`, `?status=`), get by id, status transitions (`/confirm`, `/cancel`, `/status`).

![Order CRUD](screenshots/27-crud-order.png)

#### payment-service — `/v1/payments`
Charge with mandatory `Idempotency-Key`, list, get by id, get by order, refund (only when status = `SUCCESS`).

![Payment CRUD](screenshots/28-crud-payment.png)

#### delivery-service — `/v1/deliveries` + `/v1/drivers`
Driver CRUD; assign delivery (auto-picks an active, non-busy driver and enforces same-city rule); state transitions (`PICKED_UP → IN_TRANSIT → DELIVERED`).

![Delivery CRUD](screenshots/29-crud-delivery.png)

#### notification-service — `/v1/notifications`
POST a notification, list, get by id, delete. Driven by Order and Payment services as a fire-and-forget event sink.

![Notification CRUD](screenshots/30-crud-notification.png)

---

## 6. Database Design

Each service owns its schema. The **only** intra-service FK is `order_items.order_id → orders.order_id` (CASCADE). No cross-service FKs anywhere.

### 6.1 ER diagrams (one per service)

Each service's ER diagram is rendered below. Source mermaid is in each repo's `docs/er-diagram.md`.

#### Customer Service — `customer_db` (MongoDB)
Owns `customers` and `addresses`.

![Customer ER](screenshots/19-er-customer.png)

#### Restaurant Service — `restaurant_db` (MongoDB)
Owns `restaurants` and `menu_items` (incl. `is_open`, `is_available`, `price`).

![Restaurant ER](screenshots/20-er-restaurant.png)

#### Order Service — `order_db` (PostgreSQL)
Owns `orders` and `order_items`. Only intra-service FK in the system: `order_items.order_id → orders.order_id` ON DELETE CASCADE. Includes denormalised projections `restaurant_name` and `address_city` written at order creation.

![Order ER](screenshots/21-er-order.png)

#### Payment Service — `payment_db` (PostgreSQL)
Owns `payments` and `idempotency_keys`. The idempotency table is the storage backing `Idempotency-Key` replay on `POST /v1/payments/charge`.

![Payment ER](screenshots/22-er-payment.png)

#### Delivery Service — `delivery_db` (MongoDB)
Owns `drivers` and `deliveries`. State machine: `ASSIGNED → PICKED_UP → IN_TRANSIT → DELIVERED`, with `FAILED` reachable from any non-terminal state.

![Delivery ER](screenshots/23-er-delivery.png)

#### Notification Service — `notification_db` (MongoDB)
Owns the `notifications` log (event sink for `ORDER_PLACED`, `ORDER_CONFIRMED`, `ORDER_PICKED_UP`, `ORDER_DELIVERED`, `PAYMENT_SUCCESS`, `PAYMENT_FAILED`).

![Notification ER](screenshots/24-er-notification.png)

> Source mermaid (clickable in the PDF):
> [Customer](../food-delivery-system/food-delivery-customer-service/docs/er-diagram.md) ·
> [Restaurant](../food-delivery-system/food-delivery-restaurant-service/docs/er-diagram.md) ·
> [Order](../food-delivery-system/food-delivery-order-service/docs/er-diagram.md) ·
> [Payment](../food-delivery-system/food-delivery-payment-service/docs/er-diagram.md) ·
> [Delivery](../food-delivery-system/food-delivery-delivery-service/docs/er-diagram.md) ·
> [Notification](../food-delivery-system/food-delivery-notification-service/docs/er-diagram.md)

### 6.2 Context map (data ownership)

Reproduced from [CONTEXT_MAP.md](CONTEXT_MAP.md). Full text in section 3.2 above.

### 6.3 Replicated read models

| Column (in consumer) | Source of truth | Written when | Refresh policy |
|---|---|---|---|
| `orders.restaurant_name` | restaurant.name | Order creation | Never (snapshot) |
| `orders.address_city` | address.city | Order creation | Never (used by delivery same-city rule) |
| `order_items.price` | menu_items.price | Order creation | Never (locks pricing at order time) |

### 6.4 CRUD operations with integrity constraints (per service boundary)

Each service enforces integrity at three layers: **schema** (DB-level), **application** (Joi + service code), and **state-machine** (status transitions). No cross-service constraints — those are enforced via API composition at order-create time.

| Service | Schema-level | Application-level | State machine |
|---|---|---|---|
| **customer-service** | Mongoose unique index on `customer_id` and `email`; unique index on `address_id` | Joi: required name/email/phone, regex `/^\d{10}$/` on phone; cascade-delete addresses when a customer is deleted | — |
| **restaurant-service** | Mongoose unique index on `restaurant_id` and `item_id`; rating 0–5 | Joi: required name/cuisine/city; menu item rejected if its `restaurant_id` does not exist; cascade-delete menu items when a restaurant is deleted | `is_open` toggle |
| **order-service** | Sequelize PK on `order_id`; `order_items.order_id → orders.order_id` **ON DELETE CASCADE** (only intra-service FK); ENUMs on `order_status`, `payment_status`; DECIMAL(10,2) on `order_total` and `order_items.price` | Order create runs in a Sequelize transaction (atomic order + items). Cross-service composition: validate customer exists, address belongs to customer, restaurant `is_open=true`, every item `is_available=true`, no duplicate `item_id`, ≤20 line items, qty ≤5 per line, computed total matches client total ±₹0.01 | `CREATED → CONFIRMED → PREPARING → READY → DISPATCHED → DELIVERED`; `CANCELLED` reachable from any pre-dispatch state. Invalid transitions → `INVALID_STATUS_TRANSITION 400` |
| **payment-service** | Sequelize PK on `payment_id`; unique index on `order_id` and on idempotency `key`; ENUM on `method` (CARD/UPI/COD/WALLET) and `status` (PENDING/SUCCESS/FAILED/REFUNDED) | Idempotency-Key middleware rejects with `IDEMPOTENCY_KEY_REQUIRED 400` if header missing. Charge for COD always returns `PENDING`; card/UPI/wallet returns `SUCCESS` (or `FAILED` if `simulate_failure: true`). Refund only allowed when current status = `SUCCESS` | Payment status flows: `PENDING → SUCCESS / FAILED`; `SUCCESS → REFUNDED` |
| **delivery-service** | Mongoose unique index on `delivery_id` and `order_id`; ENUM on delivery `status` (ASSIGNED/PICKED_UP/IN_TRANSIT/DELIVERED/FAILED) | Same-city rule: `order.address_city == restaurant.city` enforced at assign-time using the snapshotted projection from Order. Driver-busy check: a driver cannot be on more than one active delivery (`ASSIGNED`/`PICKED_UP`/`IN_TRANSIT`) | `ASSIGNED → PICKED_UP → IN_TRANSIT → DELIVERED`; `FAILED` reachable from any non-terminal state; `DELIVERED`/`FAILED` are terminal |
| **notification-service** | Mongoose ENUM on `type` (6 values), `channel` (3 values), `status` (PENDING/SENT/FAILED) | All POSTs validated by Joi; mock `send` always sets status = `SENT` | — |

> **Cross-service integrity is preserved without DB-level FKs**: the Order service performs API composition at create-time and snapshots the upstream values (`restaurant_name`, `address_city`, `order_items.price`) so later reads are consistent without re-fetching.

### 6.5 Seed scripts

CSV-driven, idempotent (`deleteMany` then re-insert). Seed sources are the original assignment dataset (60 customers, 82 addresses, 40 restaurants, 355 menu items, 300 orders, 871 order items, 300 payments) plus 15 generated drivers + 78 deliveries.

```bash
docker compose exec customer-service   npm run seed
docker compose exec restaurant-service npm run seed
docker compose exec order-service      npm run seed
docker compose exec payment-service    npm run seed
docker compose exec delivery-service   npm run seed
```

**Seeding 5 service databases (idempotent run):**

![Seed output — customer / restaurant / order](screenshots/06.1-seeds.png)

**Final row counts across all DBs (Postgres + Mongo):**

![Seed output — payment / delivery + final row counts](screenshots/06.2-seeds.png)

The seed run reproduces the original assignment dataset across the six service-owned databases — proving database-per-service with no shared tables.

---

## 7. Inter-Service Communication

### 7.1 Pattern

- **Sync REST** for everything in the request path (axios, 5s timeout).
- **Fire-and-forget** for non-critical writes (notifications). Caller logs warning on failure but does not fail.
- **Idempotency-Key header** mandatory on `POST /v1/payments/charge`. Replays return the original payment with `replayed: true`.
- **Correlation ID** generated at the gateway, propagated via `X-Correlation-Id` header on every downstream call, included in every log line and error response.
- **Controlled retries with jitter** — every outbound call from `order-service`, `payment-service`, and `delivery-service` is wrapped in `withRetry()` (`src/utils/retry.js`). 3 retries, exponential backoff (`100ms → 200ms → 400ms`) with up to 50% random jitter, capped at `1s`. Only network errors (`ECONNREFUSED`, `ECONNRESET`, `ETIMEDOUT`, `EAI_AGAIN`, `ENOTFOUND`) and `5xx` responses are retried — `4xx` is not retried (client error) so validation failures fail fast.
- No cross-service shared library, no shared kernel — each service is independently deployable.

### 7.2 Place-order flow with evidence

```bash
# 1. Health
curl -s http://localhost:3000/health

# 2. Place order (price = ₹157.30 × 2 + 5% tax + ₹30 delivery = ₹360.33)
curl -s -X POST http://localhost:3000/v1/orders \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: demo-001" \
  -d '{"customer_id":1,"restaurant_id":1,"address_id":1,
       "items":[{"item_id":1,"quantity":2}],"total_from_client":360.33}'
```

**Place Order — Postman:**

![Place order](screenshots/31-place-order.png)

### 7.3 Idempotency demo

Sending the same `Idempotency-Key` twice does not double-charge:

```bash
curl -s -X POST http://localhost:3000/v1/payments/charge \
  -H "Idempotency-Key: idem-001" -H "Content-Type: application/json" \
  -d '{"order_id":1,"amount":360.33,"method":"CARD"}'

# Replay — same key, returns the original payment with replayed:true
curl -s -X POST http://localhost:3000/v1/payments/charge \
  -H "Idempotency-Key: idem-001" -H "Content-Type: application/json" \
  -d '{"order_id":1,"amount":360.33,"method":"CARD"}'
```

**First charge — `replayed: false`, second charge with the same key — `replayed: true`. No double-charge.**

![Idempotency replay](screenshots/32-idempotency-replay.png)

---

## 8. Containerization (Docker)

Each service has its own `Dockerfile` (Node 20-alpine base). The shared infrastructure is orchestrated via [docker-compose.yml](docker-compose.yml).

### 8.1 Stack composition (12 containers)

| Container | Image | Host port | Role |
|---|---|---|---|
| fds-mongo | mongo:7 | 27017 | Mongo for customer/restaurant/delivery/notification |
| fds-postgres | postgres:16-alpine | 5433 | Postgres for order + payment |
| fds-jaeger | jaegertracing/all-in-one:1.62.0 | 16686 + 4318 | Distributed tracing |
| fds-prometheus | prom/prometheus:v2.55.0 | 9090 | Metrics scrape + storage |
| fds-grafana | grafana/grafana:11.3.0 | 3007 | Dashboards |
| fds-api-gateway | local build | 3000 | Edge entry |
| fds-customer-service | local build | 3001 | — |
| fds-restaurant-service | local build | 3002 | — |
| fds-order-service | local build | 3003 | — |
| fds-payment-service | local build | 3004 | — |
| fds-delivery-service | local build | 3005 | — |
| fds-notification-service | local build | 3006 | — |

### 8.2 Bring-up

```bash
cd food-delivery-infra
docker compose up -d --build
```

![docker ps — 12 containers](screenshots/02-docker-ps.png)

### 8.3 Health checks

```bash
for p in 3000 3001 3002 3003 3004 3005 3006; do
  echo -n "port $p: "
  curl -s -o /dev/null -w "%{http_code}\n" "http://localhost:$p/health"
done
```

Expected output: 7× `200`.

![Health checks — 7 services return 200](screenshots/03-health-checks.png)

### 8.4 Sample API request/response

```bash
curl -s "http://localhost:3000/v1/customers?page=1&limit=2" | jq
```

![Paginated API response with envelope](screenshots/33-sample-api.png)

---

## 9. Kubernetes (Minikube) Deployment

The same workloads also run on a local Minikube cluster. Manifests live in [k8s/](k8s/).

### 9.1 Manifest inventory

| File | Object kinds |
|---|---|
| `00-namespace.yaml` | Namespace `food-delivery` |
| `01-config.yaml` | ConfigMap (service URLs, OTel endpoint) |
| `02-secret.yaml` | Secret (DB credentials) |
| `10-mongo.yaml` | StatefulSet + headless Service + 1 Gi PVC (MongoDB 7) |
| `11-postgres.yaml` | StatefulSet + Service + 1 Gi PVC + init ConfigMap (Postgres 16) |
| `12-jaeger.yaml` | Deployment + NodePort Service (Jaeger UI on 30686) |
| `30..35-*.yaml` | Deployment + ClusterIP Service per business service |
| `36-api-gateway.yaml` | Deployment + NodePort Service (gateway on 30080) |

Every Deployment includes:
- `livenessProbe` and `readinessProbe` on `/health`
- `resources.requests` (50m CPU / 128Mi RAM) and `resources.limits` (300m / 256Mi)
- Env vars sourced from the shared ConfigMap and Secret
- `imagePullPolicy: Never` (uses locally-built images loaded into Minikube's Docker daemon)

### 9.2 Bring-up

```bash
minikube start --cpus=4 --memory=6g --driver=docker
cd food-delivery-infra/k8s
./build.sh    # builds all 7 service images into Minikube's Docker daemon
./apply.sh    # applies every manifest, waits for rollouts
```

### 9.3 Cluster state

```bash
kubectl get pods -n food-delivery -o wide
kubectl get svc -n food-delivery
```

![kubectl get pods](screenshots/34-kubectl-pods.png)

![kubectl get svc](screenshots/35-kubectl-svc.png)

### 9.4 Probes + ConfigMap proof

```bash
kubectl describe pod -n food-delivery -l app=api-gateway
```

![kubectl describe pod — probes, limits, ConfigMap, Secret](screenshots/36-kubectl-describe.png)

### 9.5 End-to-end through the cluster

```bash
# Port-forward the gateway (run in a separate terminal — keep open)
kubectl -n food-delivery port-forward svc/api-gateway 8080:3000

# In another terminal — seed and exercise
for svc in customer-service restaurant-service order-service payment-service delivery-service; do
  kubectl -n food-delivery exec deploy/$svc -- npm run seed
done

curl -s "http://localhost:8080/v1/customers?page=1&limit=3" | jq
curl -s -X POST http://localhost:8080/v1/orders \
  -H "Content-Type: application/json" -H "Idempotency-Key: k8s-001" \
  -d '{"customer_id":1,"restaurant_id":1,"address_id":1,
       "items":[{"item_id":1,"quantity":2}],"total_from_client":360.33}' | jq
```

![curl through port-forwarded K8s gateway](screenshots/37-k8s-curl.png)

![kubectl logs — structured JSON with correlationId + traceId](screenshots/38-k8s-logs.png)

---

## 10. Monitoring & Observability

### 10.1 Metrics (Prometheus + prom-client)

Every service exposes `/metrics` in Prometheus text format.

#### RED metrics (request middleware)
- `http_requests_total{method, route, status, service}` — Counter
- `http_request_duration_seconds{method, route, status, service}` — Histogram (p50/p90/p99)

#### Business metrics
- `orders_placed_total` — Counter, incremented in `order.service.js` after every successful create
- `payments_failed_total{method, reason}` — Counter, incremented when payment status is `FAILED` (triggered via `simulate_failure: true` in body)
- `delivery_assignment_latency_ms` — Histogram, observed around `delivery.service.js` `assign()`

![Prometheus targets — all 8 jobs UP](screenshots/39-prometheus-targets.png)

![Sample /metrics output (Prometheus text format)](screenshots/40-metrics-sample.png)

### 10.2 Dashboards (Grafana)

Auto-provisioned dashboard "Food Delivery — Service Health" (10 panels):

1. Orders placed (cumulative)
2. Payments failed (cumulative)
3. Delivery assign p95 latency
4. Total RPS across all services
5. Request rate per service (timeseries)
6. Error rate per service (5xx)
7. Latency p50 / p90 / p99 (all services)
8. Orders placed (rate / minute)
9. Payments failed (rate / minute) by method
10. Delivery assignment latency p50 / p95

![Grafana — Food Delivery Service Health dashboard](screenshots/41-grafana-dashboard.png)

### 10.3 Distributed tracing (OpenTelemetry + Jaeger)

Every service initializes the `@opentelemetry/sdk-node` SDK in `tracing.js` (loaded as the very first module in `server.js`). Auto-instrumentations cover Express, axios, HTTP, Mongoose, pg, etc. Traces export via OTLP HTTP to Jaeger (`http://jaeger:4318/v1/traces`).

![Jaeger search — place-order trace, 5 services, 30 spans](screenshots/42-jaeger-search.png)

![Jaeger trace timeline — span waterfall](screenshots/43-jaeger-timeline.png)

### 10.4 Structured JSON logs with correlation + trace IDs + PII masking

Every log line includes `time, service, level, msg, traceId, correlationId, ...`. The `requestLogger` middleware logs the request body for non-GET methods, and a recursive `maskObject` helper auto-masks fields named `email`, `phone`, `line1`, `address`, `card`, `card_number`, `cvv`, `pincode`.

| Field | Raw | Logged |
|---|---|---|
| email | `someone@example.com` | `s***@example.com` |
| phone | `9876543210` | `***3210` |
| line1, address, card | (any) | `***` |

```bash
curl -s -X POST http://localhost:3001/v1/customers \
  -H "Content-Type: application/json" \
  -d '{"name":"Test User","email":"someone@example.com","phone":"9876543210"}'

docker compose logs customer-service --tail=10 | grep request
```

![Structured log line with masked PII (email + phone)](screenshots/44-masked-log.png)

---

## 11. Repository Structure & How to Run

### 11.1 Repository structure

```
scalable-services-assignment/
├── food-delivery-system/                  # 7 service repos (one each)
│   ├── food-delivery-api-gateway/
│   ├── food-delivery-customer-service/
│   ├── food-delivery-restaurant-service/
│   ├── food-delivery-order-service/
│   ├── food-delivery-payment-service/
│   ├── food-delivery-delivery-service/
│   └── food-delivery-notification-service/
└── food-delivery-infra/
    ├── docker-compose.yml                 # §4 container orchestration
    ├── k8s/                               # §5 Kubernetes manifests
    ├── prometheus/                        # §6 Prometheus scrape config
    ├── grafana/                           # §6 Grafana dashboards + datasource
    ├── postman/                           # API test collection + environment
    ├── postgres-init/                     # init.sql for order_db + payment_db
    ├── CONTEXT_MAP.md                     # §2 data ownership + DDD context map
    ├── ER_DIAGRAMS.md                     # index of per-service ER diagrams
    ├── DOCKER.md                          # Docker how-to
    ├── README.md                          # local setup
    └── SUBMISSION.md                      # this file
```

### 11.2 How to run (one-page summary)

```bash
# Prerequisites: Docker Desktop, Node 20+, Postman, kubectl, minikube

# (a) Docker Compose — 12 containers
cd food-delivery-infra
docker compose up -d --build
for svc in customer-service restaurant-service order-service payment-service delivery-service; do
  docker compose exec $svc npm run seed
done

# (b) Open the dashboards
open http://localhost:3000/health     # gateway
open http://localhost:3007            # Grafana (admin/admin)
open http://localhost:9090/targets    # Prometheus
open http://localhost:16686           # Jaeger

# (c) Kubernetes — Minikube
minikube start --cpus=4 --memory=6g --driver=docker
cd k8s && ./build.sh && ./apply.sh
kubectl -n food-delivery port-forward svc/api-gateway 8080:3000   # in a separate terminal
kubectl -n food-delivery port-forward svc/jaeger 16687:16686       # in a separate terminal
for svc in customer-service restaurant-service order-service payment-service delivery-service; do
  kubectl -n food-delivery exec deploy/$svc -- npm run seed
done
```

### 11.3 Postman collection

`food-delivery-infra/postman/FoodDelivery.postman_collection.json`
- Folder **00. Health Checks** — verify all services respond
- Folders **01–06** — CRUD per service
- Folder **07. End-to-End Happy Path** — full place-order flow

Environment file: `food-delivery-infra/postman/FoodDelivery.postman_environment.json` (select **Food Delivery Local** in Postman's environment dropdown).

---

## 12. Additional Implementation Highlights

- Standardised error envelope `{ code, message, correlationId }` across all 7 services.
- OpenAPI 3.0 specs at `/openapi.json` and Swagger UI at `/docs` on every service.
- PII masking (email, phone, address, card, pincode) applied to all structured logs.
- `traceId` injected into every log line, allowing a single trace ID to link Jaeger spans with the corresponding service logs.
- Auto-provisioned Grafana dashboard combining RED and business metrics (no manual import required).
- Idempotent seed scripts — safe to re-run, no duplicates.
- Hot-reload in Docker Compose (nodemon + bind mount) for fast iteration during development.
- `apply.sh` waits for every Minikube rollout before printing service URLs.

