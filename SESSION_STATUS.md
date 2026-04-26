# Food Delivery System — Session Status

> Last updated: 2026-04-21
> Use this doc to resume work in a new session without losing context.

---

## Project Overview

Node.js microservices food-delivery system with **7 services**, running locally:

| # | Service | Port | DB | Language/Stack |
|---|---|---|---|---|
| 1 | customer-service | 3001 | MongoDB (`customer_db`) | Express + Mongoose |
| 2 | restaurant-service | 3002 | MongoDB (`restaurant_db`) | Express + Mongoose |
| 3 | order-service | 3003 | PostgreSQL (`order_db`) | Express + Sequelize |
| 4 | payment-service | 3004 | PostgreSQL (`payment_db`) | Express + Sequelize |
| 5 | delivery-service | 3005 | MongoDB (`delivery_db`) | Express + Mongoose |
| 6 | notification-service | 3006 | MongoDB (`notification_db`) | Express + Mongoose |
| 7 | api-gateway | 3000 | — | Express + http-proxy-middleware |

PostgreSQL 17 is installed via EDB installer at `/Library/PostgreSQL/17/`. Password = `postgres`. `order_db` and `payment_db` were created successfully.

MongoDB is running locally on default port 27017.

Root context doc already exists at [PROJECT_CONTEXT.md](PROJECT_CONTEXT.md).

---

## Architectural Conventions (applies to every service)

- **Response envelope (success):** `{ data, correlationId }`
- **Response envelope (error):** `{ code, message, correlationId }`
- **Correlation ID:** `X-Correlation-Id` header propagated via middleware; auto-generated if absent (uuid v4).
- **Validation:** Joi, `{ abortEarly: false, stripUnknown: true }`.
- **Pagination:** `?page=&limit=` (limit capped at 100), parsed via `utils/pagination.js`.
- **Logger:** structured JSON, emits a request-log line on `res.on("finish")`.
- **Error handler:** typed `AppError` with `code/message/status`; unknown errors → `INTERNAL_ERROR` 500.
- **Cross-service calls:** axios with 5s timeout, fire-and-forget for non-critical flows (return null on failure, log warning).
- **Cascade deletes:** done in application code, not via DB FK.
- **Auto sequential IDs** via max+1 pattern (no DB sequence).

---

## Service Status

### 1. customer-service — ✅ Done
- Endpoints: `/v1/customers` CRUD, nested `/v1/customers/:customerId/addresses`, flat `/v1/addresses/:id` for GET/PUT/DELETE.
- Business rules: email uniqueness, cascade delete addresses with customer.
- Filters: email, phone, name (regex).

### 2. restaurant-service — ✅ Done
- Endpoints: `/v1/restaurants` CRUD, toggle open/closed; nested `/v1/restaurants/:restaurantId/menu` create/list; flat `/v1/menu/:id` for update/delete + PATCH `availability` and `price`.
- Cascade delete menu items when restaurant is deleted.

### 3. order-service — ⏳ **NOT STARTED** (next up)
Must include:
- `utils/httpClient.js` with axios wrappers for:
  - customer-service: `GET /v1/customers/:id`, `GET /v1/addresses/:id`
  - restaurant-service: `GET /v1/restaurants/:id`, `GET /v1/menu/:id`
  - notification-service: `POST /v1/notifications`
- Business rules:
  - Reject if `restaurant.is_open === false`
  - Reject if any `menuItem.is_available === false`
  - Max **20 items** per order
  - Max **quantity 5** per line item
- **Pricing:** `subtotal = sum(price × qty); tax = subtotal × 0.05; delivery_fee = 30; total = subtotal + tax + delivery_fee`. Reject if client-supplied total mismatches.
- **Order snapshot:** store `restaurant_name`, `address_city` on Order; store `price_snapshot` on OrderItem.
- Endpoints:
  - `POST /v1/orders`
  - `GET /v1/orders` (filter by customer_id, status, restaurant_id)
  - `GET /v1/orders/:id`
  - `POST /v1/orders/:id/confirm`
  - `POST /v1/orders/:id/cancel`
  - `PATCH /v1/orders/:id/status` (PREPARING → READY → DISPATCHED → DELIVERED)
  - `PATCH /v1/orders/:id/payment-status` ← called by payment-service
- `.env` additions: `CUSTOMER_SERVICE_URL`, `RESTAURANT_SERVICE_URL`, `NOTIFICATION_SERVICE_URL`.

### 4. payment-service — ✅ Built, ❌ not yet smoke-tested
- Model update: status enum extended to `PENDING|SUCCESS|FAILED|REFUNDED`, added `refunded_at: DATE`.
- `middleware/idempotencyKey.js` — rejects with `400 IDEMPOTENCY_KEY_REQUIRED` if `Idempotency-Key` header missing.
- `services/payment.service.js`:
  - `charge`: checks `IdempotencyKey` table first (returns `replayed: true` if found); `COD → PENDING`, else `→ SUCCESS`; fires HTTP to order-service (PATCH payment-status) + notification-service (fire-and-forget).
  - `refund`: only `SUCCESS → REFUNDED`; sets `refunded_at`; HTTP to order-service (status `FAILED`) + notification (`PAYMENT_FAILED`).
  - `makeReference`: generates `PAY<YYYYMMDD>-<6-char-random>`.
- Routes: `POST /v1/payments/charge`, `POST /v1/payments/:id/refund`, `GET /v1/payments`, `GET /v1/payments/by-order/:orderId`, `GET /v1/payments/:id`.
- `.env`: `ORDER_SERVICE_URL=http://localhost:3003`, `NOTIFICATION_SERVICE_URL=http://localhost:3006`.

### 5. delivery-service — ✅ Done
- State machine transitions:
  ```
  ASSIGNED   → PICKED_UP | FAILED
  PICKED_UP  → IN_TRANSIT | FAILED
  IN_TRANSIT → DELIVERED  | FAILED
  DELIVERED  → (terminal)
  FAILED     → (terminal)
  ```
- `ACTIVE_STATUSES = ["ASSIGNED", "PICKED_UP", "IN_TRANSIT"]` — driver is busy if any active delivery exists.
- `pickDriver`: picks the first `is_active && !has active delivery` driver.
- Endpoints: `/v1/drivers` CRUD, `POST /v1/deliveries/assign`, `GET /v1/deliveries/by-order/:orderId`, `PATCH /v1/deliveries/:id/status`.

### 6. notification-service — ✅ Built, ❌ not yet smoke-tested
- Types: `ORDER_PLACED|ORDER_CONFIRMED|ORDER_PICKED_UP|ORDER_DELIVERED|PAYMENT_SUCCESS|PAYMENT_FAILED`
- Channels: `EMAIL|SMS|PUSH`
- `mockSend` uses `logger.info("mock_send", {...})`, sets status = `SENT`.
- Endpoints: `POST /v1/notifications`, `GET /v1/notifications`, `GET /v1/notifications/:id`, `DELETE /v1/notifications/:id`.

### 7. api-gateway — ⏳ NOT STARTED
- Wire `http-proxy-middleware`:
  - `/v1/customers`, `/v1/addresses` → `http://localhost:3001`
  - `/v1/restaurants`, `/v1/menu` → `http://localhost:3002`
  - `/v1/orders` → `http://localhost:3003`
  - `/v1/payments` → `http://localhost:3004`
  - `/v1/drivers`, `/v1/deliveries` → `http://localhost:3005`
  - `/v1/notifications` → `http://localhost:3006`

---

## Pending TODOs (in order)

1. **Build order-service** (biggest remaining piece — has cross-service HTTP calls)
2. **Smoke-test** payment-service + notification-service
3. **Wire api-gateway** with http-proxy-middleware
4. **Generate Postman collection** JSON with sample data covering every endpoint

---

## How to resume

When you start a new session, say:

> "Read [SESSION_STATUS.md](SESSION_STATUS.md) and continue from where we left off. Next task: build order-service."

I'll pick up from the order-service step and proceed through the remaining TODOs.

---

## Environment notes

- PostgreSQL binary path: `/Library/PostgreSQL/17/bin/psql`
- DBs already created: `order_db`, `payment_db` (plus the MongoDB instances listed above)
- All services have had `npm install` run (earlier issue: node_modules dirs existed but were empty).
- CSV seed data has already been imported into all collections/tables.
