# Demo Video — Shot List (≤15 min)

> Total runtime budget: **14:00** (1 min buffer).
> Per the assignment: do **NOT** explain the PDF; show the running system end-to-end.

---

## Pre-flight checklist (30 min before recording)

### A. Bring up both stacks

```bash
# Stack 1 — Docker Compose
cd /Users/teja/Desktop/assignment/scalable-services-assignment/food-delivery-infra
docker compose up -d --build
sleep 30
docker ps    # confirm 12 Up

# (re-seed only if needed — check with a count first)
# for svc in customer-service restaurant-service order-service payment-service delivery-service; do
#   docker compose exec -T $svc npm run seed
# done

# Stack 2 — Kubernetes
minikube start --cpus=4 --memory=6g --driver=docker
cd k8s && ./build.sh && ./apply.sh

# Two persistent port-forwards (open in separate terminals, KEEP OPEN during recording)
# Terminal A:
kubectl -n food-delivery port-forward svc/api-gateway 8080:3000
# Terminal B:
kubectl -n food-delivery port-forward svc/jaeger 16687:16686
```

### B. Generate traffic so dashboards have data

```bash
# 30 GETs through the Compose gateway
for i in {1..30}; do
  curl -s "http://localhost:3000/v1/customers?page=1&limit=5"   >/dev/null
  curl -s "http://localhost:3000/v1/restaurants?page=1&limit=5" >/dev/null
done

# 1 successful place-order via Compose
curl -s -X POST http://localhost:3000/v1/orders \
  -H "Content-Type: application/json" -H "Idempotency-Key: pre-demo-1" \
  -d '{"customer_id":1,"restaurant_id":1,"address_id":1,
       "items":[{"item_id":1,"quantity":2}],"total_from_client":360.33}' >/dev/null

# 1 simulated failed payment (lights up payments_failed_total)
curl -s -X POST http://localhost:3000/v1/payments/charge \
  -H "Idempotency-Key: pre-demo-fail-$(date +%s)" -H "Content-Type: application/json" \
  -d '{"order_id":1,"amount":100,"method":"CARD","simulate_failure":true}' >/dev/null
```

Wait 60s for Prometheus scrape, then verify Grafana panels are populated.

### C. Open browser tabs in this order (left to right)

1. `http://localhost:3000/docs` — gateway Swagger UI
2. `http://localhost:9090/targets` — Prometheus targets
3. `http://localhost:3007` — Grafana (already logged in admin/admin, dashboard open)
4. `http://localhost:16686` — Jaeger (Compose)
5. `http://localhost:16687` — Jaeger (K8s)

### D. Open terminal panes (Tile horizontally — top + bottom)

- Top pane: working terminal for live commands
- Bottom pane: `docker compose logs -f order-service` (to show live logs when scripted)

### E. Open Postman with environment **Food Delivery Local** selected

### F. Recording tools

- Use **QuickTime → New Screen Recording** (free, native) or OBS
- 1920×1080 minimum, 30 fps
- Record system audio + microphone
- Hide notifications: **Focus → Do Not Disturb**

---

## Scene-by-scene script

### Scene 1 — Title + Architecture (0:00 – 0:45)

**On-screen:** Cover slide (group #, app name, member names) for ~5 sec, then switch to the architecture diagram (mermaid render or your draw.io export).

**Narration:**
> "This is our Online Food Delivery system. We split the original monolithic dataset into seven independent microservices — each in its own repo, with its own database. The seven are: API Gateway, Customer, Restaurant, Order, Payment, Delivery, and Notification. Mongo backs the document-style services; Postgres backs Order and Payment because they need transactional writes. We'll demo it running on both Docker Compose and Kubernetes."

---

### Scene 2 — Docker stack live (0:45 – 1:45)

**On-screen:** Terminal.

```bash
docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}'
```

Then:

```bash
for p in 3000 3001 3002 3003 3004 3005 3006; do
  echo -n "port $p: "
  curl -s -o /dev/null -w "%{http_code}\n" "http://localhost:$p/health"
done
```

**Narration:**
> "Here's the full Docker Compose stack — twelve containers up: Mongo, Postgres, Jaeger, Prometheus, Grafana, plus our seven services. Each service exposes a /health endpoint — all returning 200."

---

### Scene 3 — Swagger / OpenAPI (1:45 – 2:15)

**On-screen:** Browser tab `http://localhost:3000/docs` (gateway Swagger UI). Scroll briefly. Then switch to `http://localhost:3001/docs` (customer-service) — expand one POST endpoint to show the request schema.

**Narration:**
> "Each service ships a versioned OpenAPI 3.0 spec — Swagger UI is auto-mounted at /docs. Here's the customer-service Create endpoint with its full schema and example body."

---

### Scene 4 — CRUD + PII masking in logs (2:15 – 3:30)

**On-screen:** Postman → folder **01. Customer** → POST Create Customer with body containing email + phone.

```json
{ "name": "Demo User", "email": "demo.user@example.com", "phone": "9876543210" }
```

Send → show **201** response.

**Narration:**
> "I'm creating a new customer with an email and a phone number — both PII."

Switch to terminal:

```bash
docker compose logs customer-service --tail=5 | grep request
```

Highlight the masked values: `d***@example.com` and `***3210`.

**Narration:**
> "Notice the structured JSON log — the request body is logged but the email is masked to first-character-plus-domain, and the phone is masked to last-four-digits. Same masking applies to address, card numbers, and pincode. This satisfies the rubric's masking requirement for PII."

---

### Scene 5 — End-to-end place-order + idempotency + DB persistence (3:30 – 6:30)

**On-screen:** Terminal.

```bash
# 1. Place order
curl -s -X POST http://localhost:3000/v1/orders \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: demo-order-1" \
  -d '{"customer_id":1,"restaurant_id":1,"address_id":1,
       "items":[{"item_id":1,"quantity":2}],"total_from_client":360.33}' | jq
```

**Narration:**
> "Now the place-order flow. The Order Service has to talk to Customer Service to validate the customer and address, Restaurant Service to validate the restaurant is open and the items are available and priced correctly, then write to its own Postgres database. Watch the response — order created, status CREATED, payment_status PENDING."

```bash
# 2. Capture order_id from response. Then: charge with idempotency
curl -s -X POST http://localhost:3000/v1/payments/charge \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: demo-pay-1" \
  -d '{"order_id":<ID>,"amount":360.33,"method":"CARD"}' | jq

# 3. Replay the SAME idempotency key — should return replayed:true
curl -s -X POST http://localhost:3000/v1/payments/charge \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: demo-pay-1" \
  -d '{"order_id":<ID>,"amount":360.33,"method":"CARD"}' | jq
```

**Narration:**
> "First charge succeeds. Now I send the exact same Idempotency-Key — the Payment service detects the replay, returns the original payment, no double-charge. This satisfies the mandatory idempotency requirement on POST /payments/charge."

```bash
# 4. Show DB persistence — Postgres
docker compose exec postgres psql -U postgres -d order_db \
  -c "SELECT order_id, customer_id, order_status, order_total, payment_status FROM orders ORDER BY order_id DESC LIMIT 3;"

docker compose exec postgres psql -U postgres -d payment_db \
  -c "SELECT payment_id, order_id, amount, method, status FROM payments ORDER BY payment_id DESC LIMIT 3;"

# 5. Mongo
docker compose exec mongo mongosh --quiet --eval \
  'db.getSiblingDB("customer_db").customers.find().sort({customer_id:-1}).limit(3).toArray()'
```

**Narration:**
> "And the data persists in the right database — Order in Postgres, Payment in Postgres, Customer in Mongo. Database-per-service: no shared tables, no cross-DB joins."

---

### Scene 6 — Monitoring (6:30 – 9:30)

**On-screen:** Browser → `http://localhost:9090/targets`.

**Narration:**
> "Prometheus scrapes /metrics on every service. All eight targets are UP."

Switch to `http://localhost:3007` → dashboard **Food Delivery — Service Health**.

**Narration (point at each panel):**
> "Grafana dashboard. Top row: orders placed, payments failed, delivery assign p95, total RPS. Below: per-service request rate and 5xx error rate, latency p50/p90/p99 across the system, and the business histograms — orders per minute, payments failed per method, delivery assignment latency."

If panels look empty, generate traffic in a side terminal:
```bash
for i in {1..50}; do curl -s "http://localhost:3000/v1/restaurants?page=1&limit=5" >/dev/null; done
```

Switch to Jaeger `http://localhost:16686` → service **api-gateway** → Find Traces → click the place-order trace.

**Narration:**
> "Jaeger distributed tracing. Picking the place-order trace — five services involved, thirty spans, depth five. You can see the gateway proxy, then order-service orchestrating: GET customer, GET address, GET restaurant, GET menu item, the Postgres write, and the fire-and-forget notification call. Every log line in our services also carries this trace ID, so you can pivot from a log to the full distributed trace."

---

### Scene 7 — Kubernetes deployment (9:30 – 12:30)

**On-screen:** Terminal.

```bash
kubectl get nodes
kubectl get pods -n food-delivery -o wide
kubectl get svc -n food-delivery
```

**Narration:**
> "The same workloads also run on Minikube. One namespace, ten pods: Mongo and Postgres as StatefulSets with persistent volume claims, Jaeger as a Deployment, plus the seven service Deployments. Six services are ClusterIP; the API Gateway and Jaeger are NodePort."

```bash
kubectl describe pod -n food-delivery -l app=order-service | head -50
```

**Narration:**
> "Each Deployment has liveness and readiness probes against /health, resource requests and limits, and pulls its env from a shared ConfigMap and Secret."

Switch to terminal that's already port-forwarding the K8s gateway on `:8080`:

```bash
curl -s http://localhost:8080/health
curl -s "http://localhost:8080/v1/customers?page=1&limit=2" | jq

# Place an order through K8s
curl -s -X POST http://localhost:8080/v1/orders \
  -H "Content-Type: application/json" \
  -H "Idempotency-Key: k8s-demo-1" \
  -d '{"customer_id":1,"restaurant_id":1,"address_id":1,
       "items":[{"item_id":1,"quantity":2}],"total_from_client":360.33}' | jq
```

**Narration:**
> "Hitting the cluster through the NodePort gateway, port-forwarded to localhost:8080. Same API, same response shape, all running on Kubernetes."

Switch to K8s Jaeger `http://localhost:16687` → click the K8s place-order trace.

**Narration:**
> "And the in-cluster Jaeger shows the same end-to-end trace — proving the inter-service calls work over Kubernetes service DNS, not just on Docker Compose."

---

### Scene 8 — Logs in K8s (12:30 – 13:00)

```bash
kubectl logs deploy/order-service -n food-delivery --tail=15
```

**Narration:**
> "Structured JSON logs in Kubernetes too — every line carries the service name, log level, correlationId, and traceId. The same masking applies."

---

### Scene 9 — Wrap (13:00 – 13:45)

**On-screen:** Brief return to architecture diagram (or just the terminal showing `docker ps` and `kubectl get pods` side by side).

**Narration:**
> "To recap: seven independent microservices, database-per-service, idempotent payments, distributed tracing, structured logs with PII masking, Prometheus metrics, Grafana dashboards — running on both Docker Compose and Kubernetes. Code is in seven separate repositories linked in the PDF. Thanks for watching."

---

## Cut-room floor (skip if running long)

| Optional shot | Where to cut from | Time saved |
|---|---|---|
| `kubectl describe pod` deep-dive | Scene 7 | ~30 sec |
| Mongo data persistence query | Scene 5 | ~30 sec |
| Swagger UI scroll-through | Scene 3 | ~20 sec |

---

## Tips

- **Run through it once dry, untimed**, then again with a stopwatch. Aim for 13:00 in the rehearsal so the real take lands ≤14:00.
- **Don't fix typos on camera** — pre-paste commands into a notes file, copy-paste in.
- **Keep Postman environment selected** to "Food Delivery Local" or copy-paste curl commands instead.
- **One take is fine.** A polished one-take demo beats a stitched supercut.
- **Upload to Google Drive** as MP4. Set link sharing to "Anyone with the link can view".

---

## Final submission checklist

- [ ] PDF generated from `SUBMISSION.md` with all 37 TODOs filled
- [ ] Video ≤ 15:00, exported as MP4
- [ ] PDF + video uploaded to Google Drive
- [ ] ZIP created: `<GroupNumber>_OnlineFoodDelivery.zip` containing the PDF (+ optionally the screenshots folder + this submission)
- [ ] ZIP uploaded to Google Drive
- [ ] Email sent to **akanksha.bharadwaj@pilani.bits-pilani.ac.in** with subject **`<GroupNumber> Online Food Delivery – Submission`** and the Drive links
- [ ] Submitted before **2026-05-03 23:59 IST**
