# Food Delivery System — Project Context

> Hand this file to Claude at the start of a new session to restore full context.
> Last updated: 2026-04-21

---

## Overview

Node.js microservices food delivery system. **7 independent services**, each in its own directory under `/Users/teja/Desktop/assignment/food-delivery-system/`.

```
food-delivery-system/
├── food-delivery-api-gateway          (port 3000 — no DB)
├── food-delivery-customer-service     (port 3001 — MongoDB)
├── food-delivery-restaurant-service   (port 3002 — MongoDB)
├── food-delivery-order-service        (port 3003 — PostgreSQL/Sequelize)
├── food-delivery-payment-service      (port 3004 — PostgreSQL/Sequelize)
├── food-delivery-delivery-service     (port 3005 — MongoDB)
└── food-delivery-notification-service (port 3006 — MongoDB)
```

---

## Architecture Rules (Critical)

- **Per-service isolated databases** — no cross-DB joins or foreign keys between services.
- **No shared DB client** — each service has its own `src/config/db.js`.
- MongoDB services use **Mongoose**; PostgreSQL services use **Sequelize ORM**.
- `connectDB()` is called in `server.js` before `app.listen()`.
- Denormalized projections (`restaurant_name`, `address_city`) are stored directly in the orders table to avoid cross-service lookups.

---

## Service → Database Mapping

| Service             | DB Engine  | Database Name     | Collections / Tables                  |
|---------------------|------------|-------------------|---------------------------------------|
| customer-service    | MongoDB    | `customer_db`     | `customers`, `addresses`              |
| restaurant-service  | MongoDB    | `restaurant_db`   | `restaurants`, `menuitems`            |
| order-service       | PostgreSQL | `order_db`        | `orders`, `order_items`               |
| payment-service     | PostgreSQL | `payment_db`      | `payments`, `idempotency_keys`        |
| delivery-service    | MongoDB    | `delivery_db`     | `drivers`, `deliveries`               |
| notification-service| MongoDB    | `notification_db` | `notifications`                       |
| api-gateway         | —          | —                 | no DB                                 |

---

## .env Files (per service)

### MongoDB services (customer, restaurant, delivery, notification)
```
PORT=<see above>
SERVICE_NAME=<service-name>
MONGO_URI=mongodb://localhost:27017/<db_name>
```

### PostgreSQL services (order, payment)
```
PORT=<see above>
SERVICE_NAME=<service-name>
DB_HOST=localhost
DB_PORT=5432
DB_NAME=<db_name>
DB_USER=postgres
DB_PASSWORD=postgres
```

---

## Dependencies (package.json)

- **All services**: `express`, `dotenv`, `axios`, `nodemon` (dev)
- **MongoDB services**: `mongoose`
- **PostgreSQL services**: `sequelize`, `pg`, `pg-hstore`
- **Seed script** (in relevant package.json): `"seed": "node seeds/seed.js"`

---

## File Structure Per Service

```
<service>/
├── server.js
├── .env
├── package.json
├── src/
│   ├── app.js             (Express app, /health endpoint only — no routes yet)
│   ├── config/
│   │   └── db.js
│   └── models/
│       └── <Model>.js
└── seeds/
    ├── seed.js
    └── data/              (CSV files go here — must be added manually)
```

---

## Models

### customer-service (Mongoose)

**Customer.js**
```js
{ customer_id: Number (unique), name: String, email: String (unique), phone: String, created_at: Date }
```

**Address.js**
```js
{ address_id: Number (unique), customer_id: Number, line1: String, area: String, city: String, pincode: String, created_at: Date }
```

### restaurant-service (Mongoose)

**Restaurant.js**
```js
{ restaurant_id: Number (unique), name: String, cuisine: String, city: String, rating: Number, is_open: Boolean, created_at: Date }
```

**MenuItem.js**
```js
{ item_id: Number (unique), restaurant_id: Number, name: String, category: String, price: Number, is_available: Boolean }
```

### order-service (Sequelize — table: `orders`, `order_items`)

**Order.js**
```js
{ order_id: INTEGER PK, customer_id, restaurant_id, address_id,
  order_status: ENUM(CREATED|CONFIRMED|PREPARING|READY|DISPATCHED|DELIVERED|CANCELLED),
  order_total: DECIMAL(10,2),
  payment_status: ENUM(PENDING|SUCCESS|FAILED),
  created_at: DATE,
  restaurant_name: STRING,   // denormalized projection
  address_city: STRING       // denormalized projection
}
// timestamps: false
```

**OrderItem.js**
```js
{ order_item_id: INTEGER PK, order_id: INTEGER (FK → orders), item_id, quantity, price: DECIMAL(10,2) }
// Order hasMany OrderItem (CASCADE), timestamps: false
```

### payment-service (Sequelize — table: `payments`, `idempotency_keys`)

**Payment.js**
```js
{ payment_id: INTEGER PK, order_id: INTEGER (unique),
  amount: DECIMAL(10,2),
  method: ENUM(CARD|UPI|COD|WALLET),
  status: ENUM(PENDING|SUCCESS|FAILED),
  reference: STRING (unique), created_at: DATE
}
// timestamps: false
```

**IdempotencyKey.js**
```js
{ id: UUID PK, key: STRING (unique), order_id: INTEGER, response_code: INTEGER, created_at: DATE }
// timestamps: false
```

### delivery-service (Mongoose)

**Driver.js**
```js
{ driver_id: Number (unique), name: String, phone: String, vehicle_type: ENUM(BIKE|SCOOTER), is_active: Boolean }
```

**Delivery.js**
```js
{ delivery_id: Number (unique), order_id: Number (unique), driver_id: Number,
  status: ENUM(ASSIGNED|PICKED_UP|IN_TRANSIT|DELIVERED|FAILED),
  assigned_at: Date, picked_at: Date, delivered_at: Date|null
}
```

### notification-service (Mongoose)

**Notification.js**
```js
{ userId: String,
  type: ENUM(ORDER_PLACED|ORDER_CONFIRMED|ORDER_PICKED_UP|ORDER_DELIVERED|PAYMENT_SUCCESS|PAYMENT_FAILED),
  channel: ENUM(EMAIL|SMS|PUSH),
  message: String,
  status: ENUM(PENDING|SENT|FAILED) default PENDING,
  metadata: Mixed
}
// timestamps: true (createdAt, updatedAt)
```

---

## Seed Scripts

### How to run
```bash
cd food-delivery-<service>-service
npm install
npm run seed
```

### CSV files needed (place in `seeds/data/`)

| Service        | Required CSV files                              |
|----------------|-------------------------------------------------|
| customer       | `ofd_customers.csv`, `ofd_addresses.csv`        |
| restaurant     | `ofd_restaurants.csv`, `ofd_menu_items.csv`     |
| order          | `ofd_orders.csv`, `ofd_order_items.csv`         |
| payment        | `ofd_payments.csv`                              |
| delivery       | **None** — data is embedded in seed.js          |
| notification   | **None** — no seed defined                      |

### Seed behavior
- All seeds check DB connectivity first (graceful error + brew command hint if down).
- All seeds are **idempotent**: clear all records then re-insert.
- CSV parsing uses Node.js built-in `readline` (no extra deps).
- `dotenv` loaded with `require("path").resolve(__dirname, "../.env")`.

### Delivery seed specifics
- 15 generated Indian drivers (driver_ids 1–15; drivers 8 & 12 are `is_active: false`).
- 43 DELIVERED orders + 35 DISPATCHED (IN_TRANSIT) orders embedded directly.
- Timestamps computed: `assigned_at = created_at + 5min`, `picked_at = +20min`, `delivered_at = +45min` (null for IN_TRANSIT).
- Driver assignment: round-robin `(driverIdx % 15) + 1`.
- Total: **78 delivery records**.

### Payment seed specifics
- Seeds `idempotency_keys` derived from payment `reference` field.
- `response_code`: SUCCESS→200, FAILED→402, PENDING→202.

### Order seed specifics
- Contains hardcoded `RESTAURANT_NAMES` map (40 entries) and `ADDRESS_CITIES` map (82 entries).
- These populate `restaurant_name` and `address_city` denormalized columns.

---

## Current State (as of 2026-04-21)

### Done
- [x] All `src/config/db.js` files created (5 DB services)
- [x] All model files created/updated to match CSV schemas exactly
- [x] All `server.js` files updated to call `connectDB()` before listen
- [x] All seed scripts created (5 DB services)
- [x] `.env` files updated with DB connection vars
- [x] `package.json` updated with dependencies + `seed` script

### Not done yet (pending user confirmation)
- [ ] API routes & controllers — all services still only expose `GET /health`
- [ ] API Gateway routing/proxying logic
- [ ] Inter-service communication (e.g., order → payment → delivery event flow)
- [ ] Notification service seed data

---

## Key Design Decisions

1. **No cross-DB foreign keys** — each service is fully isolated.
2. **Denormalized projections in orders** — `restaurant_name` and `address_city` stored in the DB row to avoid sync calls to other services.
3. **Idempotency keys seeded from payment references** — one key per payment, key = reference string.
4. **Delivery data generated, not from CSV** — timestamps derived from order `created_at` + fixed offsets.
5. `sequelize.sync({ alter: true })` — auto-creates/alters tables on startup for PostgreSQL services.
6. MongoDB services use default Mongoose `__v` and `_id` (not suppressed).

---

## Quick Reference: Port Map

| Port | Service               |
|------|-----------------------|
| 3000 | api-gateway           |
| 3001 | customer-service      |
| 3002 | restaurant-service    |
| 3003 | order-service         |
| 3004 | payment-service       |
| 3005 | delivery-service      |
| 3006 | notification-service  |
