# Context Map — Food Delivery System

The system is composed of **6 bounded contexts** (one per service, excluding the stateless API gateway). Each owns its schema and is the single source of truth for its facts. All cross-context traffic is **synchronous HTTP** — no message broker, no shared DB.

## 1. Service graph

```mermaid
flowchart LR
    Client([Client / Postman])
    GW[API Gateway<br/>:3000<br/><i>no DB</i>]

    subgraph Sources of truth
        C[Customer<br/>:3001<br/>Mongo]
        R[Restaurant<br/>:3002<br/>Mongo]
    end

    subgraph Orchestrators
        O[Order<br/>:3003<br/>Postgres]
        P[Payment<br/>:3004<br/>Postgres]
        D[Delivery<br/>:3005<br/>Mongo]
    end

    N[Notification<br/>:3006<br/>Mongo<br/><i>sink</i>]

    Client --> GW
    GW --> C
    GW --> R
    GW --> O
    GW --> P
    GW --> D
    GW --> N

    O -- "GET customer, address" --> C
    O -- "GET restaurant, menu item" --> R
    O -. "POST notifications (fire-and-forget)" .-> N

    P -- "PATCH order payment_status" --> O
    P -. "POST notifications (fire-and-forget)" .-> N

    D -- "GET order (address_city, restaurant_id)" --> O
    D -- "GET restaurant (city)" --> R

    classDef sot fill:#e8f5e9,stroke:#2e7d32;
    classDef orch fill:#e3f2fd,stroke:#1565c0;
    classDef sink fill:#fff3e0,stroke:#e65100;
    class C,R sot;
    class O,P,D orch;
    class N sink;
```

**Legend**
- Solid arrow = synchronous HTTP, **caller blocks on response** (failure propagates as `DOWNSTREAM_UNAVAILABLE` 500).
- Dotted arrow = **fire-and-forget** (errors are logged at warn level; caller does not fail).

## 1a. Place-order sequence diagram

End-to-end happy-path flow for `POST /v1/orders → POST /v1/payments/charge → POST /v1/deliveries/assign`. Solid arrows are synchronous REST calls (caller blocks). Dashed arrows are fire-and-forget notifications.

```mermaid
sequenceDiagram
    autonumber
    participant Client
    participant GW as API Gateway<br/>:3000
    participant O as Order Service<br/>:3003<br/>(Postgres)
    participant C as Customer Service<br/>:3001<br/>(Mongo)
    participant R as Restaurant Service<br/>:3002<br/>(Mongo)
    participant P as Payment Service<br/>:3004<br/>(Postgres)
    participant D as Delivery Service<br/>:3005<br/>(Mongo)
    participant N as Notification Service<br/>:3006<br/>(Mongo)

    Note over Client,GW: X-Correlation-Id auto-generated at gateway,<br/>propagated on every downstream call

    Client->>GW: POST /v1/orders<br/>Idempotency-Key, body
    GW->>O: POST /v1/orders

    O->>C: GET /v1/customers/:id
    C-->>O: 200 customer
    O->>C: GET /v1/addresses/:id
    C-->>O: 200 address (city snapshot)

    O->>R: GET /v1/restaurants/:id
    R-->>O: 200 restaurant<br/>(check is_open)
    loop for each line item
        O->>R: GET /v1/menu/:item_id
        R-->>O: 200 menu item<br/>(check is_available, price)
    end

    Note over O: Validate rules:<br/>- ≤20 items, qty ≤5<br/>- restaurant is_open<br/>- items is_available<br/>- total = subtotal + 5% tax + ₹30<br/>- client total matches (±₹0.01)

    O->>O: BEGIN TX → INSERT orders<br/>+ order_items (Postgres)<br/>+ snapshot restaurant_name, address_city
    O--)N: POST /v1/notifications<br/>type=ORDER_PLACED<br/>(fire-and-forget)
    O-->>GW: 201 order created<br/>order_status=CREATED<br/>payment_status=PENDING
    GW-->>Client: 201 order

    Client->>GW: POST /v1/payments/charge<br/>Idempotency-Key, order_id, amount, method
    GW->>P: POST /v1/payments/charge

    alt Idempotency-Key already seen
        P->>P: SELECT idempotency_keys<br/>→ row exists
        P-->>GW: 200 { payment, replayed: true }
    else New key
        P->>P: INSERT payment + idempotency_key (Postgres)<br/>status = COD ? PENDING : SUCCESS
        P->>O: PATCH /v1/orders/:id/payment-status
        O-->>P: 200
        P--)N: POST /v1/notifications<br/>type=PAYMENT_SUCCESS<br/>(fire-and-forget)
        P-->>GW: 201 { payment, replayed: false }
    end
    GW-->>Client: 201 payment

    Client->>GW: POST /v1/orders/:id/confirm
    GW->>O: POST /v1/orders/:id/confirm
    O->>O: UPDATE orders SET order_status=CONFIRMED
    O--)N: POST /v1/notifications<br/>type=ORDER_CONFIRMED
    O-->>GW: 200 confirmed

    Client->>GW: POST /v1/deliveries/assign
    GW->>D: POST /v1/deliveries/assign
    D->>O: GET /v1/orders/:id
    O-->>D: 200 order (address_city snapshot)
    D->>R: GET /v1/restaurants/:id
    R-->>D: 200 restaurant (live city)
    Note over D: Same-city rule:<br/>order.address_city == restaurant.city
    D->>D: pickDriver() — first<br/>is_active && !busy
    D->>D: INSERT delivery (Mongo)<br/>status=ASSIGNED
    D-->>GW: 201 delivery
    GW-->>Client: 201 delivery
```

### Key properties illustrated

- **Database-per-service** — every persistence call is to the calling service's own DB. No cross-service DB access.
- **Idempotency** — the alt-block on payment shows the replay path returning the original record without writing anything new.
- **Replicated read models** — `address_city` is snapshotted into the order at create time, then re-read by the delivery service. The delivery service does **not** call customer-service to get the address city.
- **Fire-and-forget** — dashed arrows to notification-service do not block the caller; failures only log a warning.
- **Resilience** — every cross-service axios call has a 5 s timeout. Failed *critical* calls bubble up as `DOWNSTREAM_UNAVAILABLE 500`; failed *non-critical* calls (notifications) are swallowed.

## 2. Bounded contexts

| # | Context | Role | DB | Independence |
|---|---|---|---|---|
| 1 | Customer | Source of truth for customer identity & delivery addresses | `customer_db` (Mongo) | No outbound calls |
| 2 | Restaurant | Source of truth for restaurants & menu items, including `is_open` and `is_available` flags | `restaurant_db` (Mongo) | No outbound calls |
| 3 | Order | Orchestrator — composes a customer + address + restaurant + items into a priced order | `order_db` (Postgres) | Calls customer, restaurant; notifies notification |
| 4 | Payment | Owns charge/refund lifecycle and idempotency | `payment_db` (Postgres) | Calls order (back-propagate payment_status); notifies notification |
| 5 | Delivery | Owns drivers and delivery lifecycle; enforces same-city rule | `delivery_db` (Mongo) | Calls order + restaurant (for same-city check) |
| 6 | Notification | Event log / delivery sink | `notification_db` (Mongo) | No outbound calls |

## 3. Data ownership matrix

Each fact belongs to **exactly one** service.

| Entity / Fact | Owner | Mutable by | Read by (sync HTTP) |
|---|---|---|---|
| `customers` | Customer | Customer | Order (at create-time) |
| `addresses` | Customer | Customer | Order (at create-time) |
| `restaurants` (incl. `is_open`, `city`) | Restaurant | Restaurant | Order, Delivery |
| `menu_items` (incl. `is_available`, `price`) | Restaurant | Restaurant | Order |
| `orders` (+ `order_status`) | Order | Order | Payment (for charge), Delivery (for city check) |
| `orders.payment_status` | Order (column), Payment (writer) | Payment via PATCH; Order internally | Clients |
| `order_items` | Order | Order | Order only |
| `payments` | Payment | Payment | Clients, Order (indirectly via payment_status) |
| `idempotency_keys` | Payment | Payment | Payment only |
| `drivers` | Delivery | Delivery | Delivery only |
| `deliveries` | Delivery | Delivery | Clients |
| `notifications` | Notification | Notification | Clients |

## 4. Replicated read models (projections)

A small amount of data is **copied** across context boundaries to avoid chatty reads and to preserve a historical snapshot. These projections are write-once, taken at event time, and are **not refreshed**.

| Column (in consumer) | Source of truth | Written when | Refresh policy | Purpose |
|---|---|---|---|---|
| `orders.restaurant_name` | `restaurants.name` | Order creation | Never | Display on order detail without re-hitting restaurant-service |
| `orders.address_city` | `addresses.city` | Order creation | Never | Used by delivery-service for the same-city rule; also historical record |
| `order_items.price` | `menu_items.price` | Order creation | Never | Locks pricing at time of order (prevents price drift from retroactively changing totals) |

These projections make each service independently queryable even if the upstream service is offline.

## 5. Integration patterns (per DDD context-map vocabulary)

| Relationship | Upstream (publisher) | Downstream (consumer) | Pattern |
|---|---|---|---|
| Order ← Customer | Customer | Order | **Conformist** — Order consumes Customer's schema as-is |
| Order ← Restaurant | Restaurant | Order | **Conformist** — Order consumes Restaurant's schema as-is |
| Order ← Payment | Payment | Order | **Customer / Supplier** — Payment notifies Order of payment status via PATCH; Order exposes a dedicated endpoint |
| Delivery ← Order + Restaurant | Order, Restaurant | Delivery | **Conformist** for both — Delivery reads for the same-city check |
| Notification ← {Order, Payment} | Order, Payment | Notification | **Published Language** via a small stable envelope `{userId, type, channel, message, metadata}` |

No **shared kernel** exists (no shared library of domain objects). No **anti-corruption layer** is necessary since the services are internal and share a team.

## 6. Failure / consistency properties

| Scenario | Behaviour |
|---|---|
| Customer-service down during order create | Order creation fails fast with `DOWNSTREAM_UNAVAILABLE` 500. No partial order is written (Sequelize transaction rolls back). |
| Notification-service down | Order/Payment requests still succeed — fire-and-forget is logged as `notification_failed` warn but does not fail the caller. |
| Order-service down during payment charge | Payment row is still written; `updateOrderPaymentStatus` fails silently (logged). Order's `payment_status` will be out of sync until the next sync path. *(Known gap — would be resolved by an outbox pattern in a real system.)* |
| Restaurant updates `city` after orders exist | Existing orders keep their snapshotted `address_city` / `restaurant_name`. Future orders reflect the new value. |
| Same-city rule evasion | Address or restaurant city edited after order-create but before delivery assign — delivery-service enforces the check at `assign()` time using **live** restaurant data + **snapshotted** order `address_city`. |

## 7. Correlation ID propagation

Every request receives an `X-Correlation-Id` header at the gateway (or generated at service ingress if absent). It is:
- Logged by `requestLogger` in every service.
- Forwarded on all outbound HTTP calls (`httpClient.js` in each service sets the header).
- Returned in every error response body.

This is the only cross-context metadata that is always present — it is the tracing backbone, not a domain fact.

---

**See also**
- [ER_DIAGRAMS.md](ER_DIAGRAMS.md) — per-service schemas.
- Each service's `docs/er-diagram.md` — entity details + the service's own "Cross-service references" and "Published facts" sections.
- [PROJECT_CONTEXT.md](PROJECT_CONTEXT.md) — environment / wiring / ports.
