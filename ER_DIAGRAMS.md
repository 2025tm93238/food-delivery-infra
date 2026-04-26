# ER Diagrams — Food Delivery System

Per the database-per-service rule, each service owns its schema. A separate ER diagram lives alongside each service's OpenAPI spec in its `docs/` folder.

| # | Service | DB Engine | ER Diagram |
|---|---|---|---|
| 1 | Customer | MongoDB | [food-delivery-customer-service/docs/er-diagram.md](food-delivery-customer-service/docs/er-diagram.md) |
| 2 | Restaurant | MongoDB | [food-delivery-restaurant-service/docs/er-diagram.md](food-delivery-restaurant-service/docs/er-diagram.md) |
| 3 | Order | PostgreSQL | [food-delivery-order-service/docs/er-diagram.md](food-delivery-order-service/docs/er-diagram.md) |
| 4 | Payment | PostgreSQL | [food-delivery-payment-service/docs/er-diagram.md](food-delivery-payment-service/docs/er-diagram.md) |
| 5 | Delivery | MongoDB | [food-delivery-delivery-service/docs/er-diagram.md](food-delivery-delivery-service/docs/er-diagram.md) |
| 6 | Notification | MongoDB | [food-delivery-notification-service/docs/er-diagram.md](food-delivery-notification-service/docs/er-diagram.md) |

## How to view

- **GitHub / VSCode markdown preview** — Mermaid renders inline, no extra tooling needed.
- **VSCode:** install the "Markdown Preview Mermaid Support" extension if the diagram shows as a code block instead of an image.

## Notation

- `PK` — primary key
- `FK` — foreign key (only called out when a **real** DB-level FK exists; intra-service only)
- "logical ref" — a column that points at another service's entity but has **no DB-level constraint**. This is intentional under the database-per-service rule.
- Each diagram ends with two sections: **Cross-service references** (what this service depends on, owned elsewhere) and **Published facts** (what this service is the source of truth for). Together these form the context map for Part 2.
