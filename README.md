# Food Delivery System — Local Setup Guide

A Node.js microservices-based food delivery backend. This guide walks through everything a teammate needs to get the system running on their laptop.

---

## 1. Architecture at a glance

```
                          ┌────────────────────┐
                          │   API Gateway      │ :3000
                          │   (single entry)   │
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

| # | Service | Port | DB | DB Name |
|---|---|---|---|---|
| 1 | api-gateway | 3000 | — | — |
| 2 | customer-service | 3001 | MongoDB | `customer_db` |
| 3 | restaurant-service | 3002 | MongoDB | `restaurant_db` |
| 4 | order-service | 3003 | PostgreSQL | `order_db` |
| 5 | payment-service | 3004 | PostgreSQL | `payment_db` |
| 6 | delivery-service | 3005 | MongoDB | `delivery_db` |
| 7 | notification-service | 3006 | MongoDB | `notification_db` |

Key conventions used by **every** service:

- Response envelope (success): `{ "data": ..., "correlationId": "..." }`
- Response envelope (error): `{ "code": "...", "message": "...", "correlationId": "..." }`
- Correlation ID header: `X-Correlation-Id` (auto-generated at the gateway, propagated to every downstream call)
- Pagination: `?page=1&limit=10` (max limit 100)
- Validation: Joi, returns `400 VALIDATION_ERROR` with field-level messages

---

## 2. Prerequisites

Install these once on your machine:

| Tool | Version | How to install (macOS) |
|---|---|---|
| **Node.js** | 18+ | `brew install node` |
| **npm** | comes with Node | — |
| **MongoDB** | 6.x or 7.x | `brew tap mongodb/brew && brew install mongodb-community@7.0` |
| **PostgreSQL** | 14+ (we use 17) | [EDB installer](https://www.enterprisedb.com/downloads/postgres-postgresql-downloads) OR `brew install postgresql@17` |
| **Postman** | latest | [postman.com/downloads](https://www.postman.com/downloads/) |

**Start the databases:**

```bash
# MongoDB (keeps running until you stop it)
brew services start mongodb-community@7.0

# PostgreSQL — if installed via EDB, it auto-starts on login.
# If via brew:
brew services start postgresql@17
```

Confirm they are up:

```bash
# Mongo
mongosh --eval "db.runCommand({ping:1})"
# Postgres
psql -U postgres -h localhost -c "SELECT 1"
# (If brew-installed postgres has no password, add a password or adjust .env files.)
```

---

## 3. Create the PostgreSQL databases

Only `order-service` and `payment-service` use Postgres. Create their DBs once:

```bash
# Default credentials used in .env files: user=postgres, password=postgres
PGPASSWORD=postgres psql -U postgres -h localhost -c "CREATE DATABASE order_db;"
PGPASSWORD=postgres psql -U postgres -h localhost -c "CREATE DATABASE payment_db;"
```

If your postgres password is different, edit the `.env` file in **both** Postgres services (see section 5).

MongoDB creates databases automatically on first write — no setup needed.

---

## 4. Clone and install dependencies

```bash
cd ~/Desktop/assignment/food-delivery-system

# Install deps in each service (one-time)
for d in food-delivery-*; do
  echo "── Installing $d"
  (cd "$d" && npm install)
done
```

---

## 5. Environment files

Each service has its own `.env`. They are already committed with sensible local defaults. **Review them once** and tweak if your Postgres password differs or if a port is already in use.

| Service | File |
|---|---|
| api-gateway | [food-delivery-api-gateway/.env](food-delivery-api-gateway/.env) |
| customer-service | [food-delivery-customer-service/.env](food-delivery-customer-service/.env) |
| restaurant-service | [food-delivery-restaurant-service/.env](food-delivery-restaurant-service/.env) |
| order-service | [food-delivery-order-service/.env](food-delivery-order-service/.env) |
| payment-service | [food-delivery-payment-service/.env](food-delivery-payment-service/.env) |
| delivery-service | [food-delivery-delivery-service/.env](food-delivery-delivery-service/.env) |
| notification-service | [food-delivery-notification-service/.env](food-delivery-notification-service/.env) |

The Postgres services expect:

```
DB_HOST=localhost
DB_PORT=5432
DB_USER=postgres
DB_PASSWORD=postgres
```

Mongo services expect:

```
MONGO_URI=mongodb://localhost:27017/<service_db>
```

Cross-service URLs (e.g., `ORDER_SERVICE_URL`, `CUSTOMER_SERVICE_URL`) are already set to the local defaults.

---

## 6. Seed the databases (optional but recommended)

CSV seed data lives under `<service>/seeds/data/`. To load it:

```bash
cd food-delivery-customer-service && npm run seed && cd ..
cd food-delivery-restaurant-service && npm run seed && cd ..
cd food-delivery-order-service && npm run seed && cd ..
cd food-delivery-payment-service && npm run seed && cd ..
cd food-delivery-delivery-service && npm run seed && cd ..
cd food-delivery-notification-service && npm run seed && cd ..
```

This gives you pre-populated customers, restaurants, menu items, drivers, etc. so you can start exercising the APIs immediately.

---

## 7. Run the services

Open **7 terminal tabs** (or use a process manager like `concurrently` / `pm2`). Run one service per tab:

```bash
# Tab 1
cd food-delivery-customer-service && npm run dev

# Tab 2
cd food-delivery-restaurant-service && npm run dev

# Tab 3
cd food-delivery-order-service && npm run dev

# Tab 4
cd food-delivery-payment-service && npm run dev

# Tab 5
cd food-delivery-delivery-service && npm run dev

# Tab 6
cd food-delivery-notification-service && npm run dev

# Tab 7 — start LAST, after the others are up
cd food-delivery-api-gateway && npm run dev
```

Each tab should log something like:

```
customer-service running on port 3001
```

### Quick sanity check

```bash
curl http://localhost:3000/health           # gateway
curl http://localhost:3000/v1/customers     # proxied → customer-service
```

---

## 8. Test with Postman

Both files live under [postman/](postman/):

1. **Import the collection:** `postman/FoodDelivery.postman_collection.json`
2. **Import the environment:** `postman/FoodDelivery.postman_environment.json`
3. In the **top-right dropdown** of Postman, select **"Food Delivery Local"**.
4. Start with the **"00. Health Checks"** folder to confirm all services respond.
5. Then run **"07. End-to-End Happy Path"** top-to-bottom — it creates a customer, restaurant, menu item, places an order, charges payment, and tracks delivery through the full lifecycle.

Tips:

- The collection's `baseUrl` points to the gateway (`http://localhost:3000`). To hit a service directly (bypassing the gateway), switch `baseUrl` in the environment to e.g. `{{orderUrl}}`.
- Request-level test scripts auto-capture IDs (`orderId`, `paymentId`, `deliveryId`) into env vars, so later requests reuse them.
- The `POST /v1/payments/charge` request sends an `Idempotency-Key` header. Replaying the same key returns the original payment with `replayed: true` — no duplicate charge.

---

## 9. Handy scripts

```bash
# Kill everything running on the service ports
for p in 3000 3001 3002 3003 3004 3005 3006; do
  lsof -ti tcp:$p | xargs kill -9 2>/dev/null
done

# Tail all service logs in one pane (run from project root, requires `concurrently` globally)
# npx concurrently "cd food-delivery-api-gateway && npm run dev" "cd food-delivery-customer-service && npm run dev" ...
```

---

## 10. Troubleshooting

| Symptom | Fix |
|---|---|
| `getaddrinfo ENOTFOUND {{gatewayUrl}}` in Postman | Select **"Food Delivery Local"** in Postman's top-right environment dropdown. |
| `Error: Cannot find module 'mongoose'` / `sequelize` | Run `npm install` inside that service directory. |
| `EADDRINUSE: address already in use :::300x` | Another process is on that port. Kill it with `lsof -ti tcp:300x \| xargs kill -9`. |
| `Order DB connection error: password authentication failed` | Your Postgres password differs from `postgres`. Update `DB_PASSWORD` in [food-delivery-order-service/.env](food-delivery-order-service/.env) and [food-delivery-payment-service/.env](food-delivery-payment-service/.env). |
| `ROUTE_NOT_FOUND` on the gateway for a valid path | Make sure you restarted the gateway after any `src/app.js` change. Dev mode (`npm run dev`) uses nodemon and should auto-restart. |
| MongoDB connection hangs | `brew services restart mongodb-community@7.0`. |
| Seeds fail saying duplicate key | The collection/table already has data. Either skip seeding or drop the DB first: `mongosh <db> --eval "db.dropDatabase()"` or `DROP DATABASE ...`. |
| Gateway 502 `SERVICE_UNAVAILABLE` | The target service is not running. Check that service's terminal tab. |

---

## 11. Common API flows

### Place an order end-to-end

```
POST   /v1/customers                          → create customer
POST   /v1/customers/:id/addresses            → add address
POST   /v1/restaurants                        → create restaurant (or seed)
POST   /v1/restaurants/:id/menu               → add menu item
POST   /v1/orders                             → place order (validates stock, pricing)
POST   /v1/orders/:id/confirm                 → CREATED → CONFIRMED
POST   /v1/payments/charge  (Idempotency-Key) → pays; order payment_status auto-synced
PATCH  /v1/orders/:id/status                  → PREPARING → READY
POST   /v1/deliveries/assign                  → picks available driver
PATCH  /v1/deliveries/:id/status              → PICKED_UP → IN_TRANSIT → DELIVERED
PATCH  /v1/orders/:id/status                  → DISPATCHED → DELIVERED
```

### Order pricing formula

```
subtotal      = Σ (menuItem.price × quantity)
tax           = subtotal × 0.05
delivery_fee  = 30
total         = subtotal + tax + delivery_fee
```

The order-service **rejects** the request if the client-supplied `total_from_client` doesn't match the server-computed total within ₹0.01 tolerance.

### Order constraints

- Max **20 line items** per order
- Max **quantity 5** per line item
- Duplicate `item_id` in the same order is rejected
- Rejected if restaurant is closed (`is_open: false`)
- Rejected if any item is unavailable (`is_available: false`)

---

## 12. Project layout

```
food-delivery-system/
├── README.md                      ← this file
├── PROJECT_CONTEXT.md             ← design decisions, spec
├── SESSION_STATUS.md              ← dev log / progress
├── postman/
│   ├── FoodDelivery.postman_collection.json
│   └── FoodDelivery.postman_environment.json
├── food-delivery-api-gateway/
├── food-delivery-customer-service/
├── food-delivery-restaurant-service/
├── food-delivery-order-service/
├── food-delivery-payment-service/
├── food-delivery-delivery-service/
└── food-delivery-notification-service/
```

Every service follows the same internal structure:

```
<service>/
├── .env
├── server.js                      ← boots the app
├── seeds/
│   ├── seed.js
│   └── data/*.csv
└── src/
    ├── app.js                     ← express wiring
    ├── config/db.js
    ├── middleware/
    │   ├── correlationId.js
    │   ├── logger.js
    │   ├── errorHandler.js
    │   └── validate.js
    ├── models/
    ├── validators/
    ├── services/
    ├── controllers/
    ├── routes/
    └── utils/
        ├── errors.js
        ├── pagination.js
        ├── response.js
        └── httpClient.js          ← (only in services that call others)
```

---

## 13. Who to ask

- **Setup issues / DB connection:** check section 10 first, then ping the team.
- **API contract questions:** see the Postman collection — every endpoint is documented there with a sample body.
- **Design questions:** [PROJECT_CONTEXT.md](PROJECT_CONTEXT.md) has the original spec and decisions.

Happy shipping.
