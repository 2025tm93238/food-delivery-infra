# Docker Guide — Food Delivery System

Everything you need to run, debug, and maintain the app via Docker Compose.

All commands run from the project root: `/Users/teja/Desktop/assignment/food-delivery-system/`.

---

## 1. Prerequisites

- Docker Desktop running (`docker --version` → should print a version)
- Ports free on host: `3000, 3001, 3002, 3003, 3004, 3005, 3006, 27017, 5433`
  - If `5432` is taken by host Postgres, compose maps it to `5433` (see `docker-compose.yml`)
  - If `27017` is taken by host Mongo, stop it with `brew services stop mongodb-community`

---

## 2. First-time setup

```bash
# Build images + start all services (mongo, postgres, 7 services)
docker compose up -d --build

# Verify everything is running
docker ps

# Seed databases (one-off — notification-service has no seed)
docker compose exec customer-service npm run seed
docker compose exec restaurant-service npm run seed
docker compose exec delivery-service npm run seed
docker compose exec order-service npm run seed
docker compose exec payment-service npm run seed
```

First build takes a few minutes (pulls base images, installs npm deps). Subsequent runs are fast.

---

## 3. Daily workflow commands

| Task | Command |
|---|---|
| Start everything | `docker compose up -d` |
| Stop everything (keep data) | `docker compose down` |
| Stop + wipe databases | `docker compose down -v` |
| Restart all | `docker compose restart` |
| See running containers | `docker ps` |
| See all (including stopped) | `docker ps -a` |
| Tail logs of all services | `docker compose logs -f` |
| Tail logs of one service | `docker compose logs -f order-service` |

---

## 4. Rebuilding after code / config changes

Because services are bind-mounted, **code changes hot-reload automatically** (nodemon watches).

You only need to rebuild the image when:
- `package.json` changes (new dependency)
- `Dockerfile` changes
- `.dockerignore` changes

```bash
# Rebuild one service
docker compose up -d --build customer-service

# Rebuild all
docker compose up -d --build
```

`docker-compose.yml` env changes: rebuild is NOT needed, but a restart is:
```bash
docker compose up -d   # compose detects config drift and recreates affected containers
```

---

## 5. Health checks

```bash
# Through the gateway
curl http://localhost:3000/health

# Direct to each service
curl http://localhost:3001/health   # customer
curl http://localhost:3002/health   # restaurant
curl http://localhost:3003/health   # order
curl http://localhost:3004/health   # payment
curl http://localhost:3005/health   # delivery
curl http://localhost:3006/health   # notification
```

All should return `{"status":"UP", ...}`.

---

## 6. Testing APIs

```bash
# Always quote URLs with query params (zsh globs ? and &)
curl "http://localhost:3000/v1/customers?page=1&limit=10"

# Or test individual services directly
curl "http://localhost:3001/v1/customers?page=1&limit=10"
```

For full flows, use the Postman collection at `postman/FoodDelivery.postman_collection.json` with environment `postman/FoodDelivery.postman_environment.json`.

---

## 7. Working with a single service

| Task | Command |
|---|---|
| Start one service | `docker compose up -d customer-service` |
| Stop one service | `docker compose stop customer-service` |
| Restart one service | `docker compose restart customer-service` |
| Tail one service's logs | `docker compose logs -f customer-service` |
| Shell into a running container | `docker compose exec customer-service sh` |
| Run an ad-hoc command in a service | `docker compose exec customer-service npm run seed` |
| Run a one-off container (service not running) | `docker compose run --rm customer-service npm run seed` |

---

## 8. Database access

### MongoDB (inside container)

```bash
# Mongo shell in the container
docker compose exec mongo mongosh

# Specific DB query
docker compose exec mongo mongosh customer_db --quiet --eval "db.customers.countDocuments()"

# List all DBs
docker compose exec mongo mongosh --quiet --eval "db.adminCommand('listDatabases')"
```

### MongoDB (from host — Compass / mongosh)

Connect to: `mongodb://localhost:27017`

### Postgres (inside container)

```bash
# psql into order_db
docker compose exec postgres psql -U postgres -d order_db

# psql into payment_db
docker compose exec postgres psql -U postgres -d payment_db

# Quick query without interactive shell
docker compose exec postgres psql -U postgres -d order_db -c "SELECT COUNT(*) FROM orders;"
```

### Postgres (from host — DBeaver / psql)

- Host: `localhost`
- Port: `5433` (remapped to avoid clash with host Postgres on 5432)
- User: `postgres`
- Password: `postgres`
- Databases: `order_db`, `payment_db`

```bash
psql -h localhost -p 5433 -U postgres -d order_db
```

---

## 9. Seeding / reseeding

Seed scripts are **idempotent** — they `deleteMany` then re-insert. Safe to re-run.

```bash
# Reseed a single service
docker compose exec customer-service npm run seed

# Reseed all at once
for svc in customer-service restaurant-service delivery-service order-service payment-service; do
  docker compose exec -T "$svc" npm run seed
done
```

---

## 10. Troubleshooting

| Problem | Fix |
|---|---|
| `port is already allocated` | Something on host uses that port. Either stop it (`brew services stop ...`) or remap in `docker-compose.yml` (e.g., `"5433:5432"`) |
| Service crash-loops | `docker compose logs <service>` to see the error |
| Service can't reach DB | DB hostname inside compose is `mongo` or `postgres`, **not** `localhost`. Check the service's `environment:` block in `docker-compose.yml` |
| Code change not reflected | Check `docker compose logs <service>` — nodemon should print a restart. If not, try `docker compose restart <service>` |
| "Module not found" after adding a package | Rebuild: `docker compose up -d --build <service>` |
| DB has stale / bad data | Wipe volumes: `docker compose down -v && docker compose up -d && <reseed>` |
| `docker compose up` hangs on build | Check Docker Desktop resources (CPU/RAM). 4GB+ RAM recommended |
| Want to start fresh | `docker compose down -v && docker system prune -f && docker compose up -d --build` |

---

## 11. Cleanup commands

```bash
# Stop containers, keep volumes (data safe)
docker compose down

# Stop containers + delete volumes (data GONE)
docker compose down -v

# Delete all dangling images/build cache (reclaim disk)
docker system prune -f

# Nuclear option — remove all stopped containers, unused networks, dangling images, unused volumes
docker system prune -a --volumes
```

---

## 12. Container → host port map

| Service | Container port | Host port |
|---|---|---|
| api-gateway | 3000 | 3000 |
| customer-service | 3001 | 3001 |
| restaurant-service | 3002 | 3002 |
| order-service | 3003 | 3003 |
| payment-service | 3004 | 3004 |
| delivery-service | 3005 | 3005 |
| notification-service | 3006 | 3006 |
| mongo | 27017 | 27017 |
| postgres | 5432 | **5433** |

Inside the compose network, services address each other by container name on the **container** port (e.g., `http://customer-service:3001`, `postgres:5432`). Host port mappings only matter for access from your Mac.

---

## 13. Verifying the setup (evidence checklist)

```bash
# All 9 containers should show "Up" / "healthy"
docker ps

# All 7 service health endpoints should return 200
for p in 3000 3001 3002 3003 3004 3005 3006; do
  echo -n "port $p: "
  curl -s -o /dev/null -w "%{http_code}\n" "http://localhost:$p/health"
done

# Sample end-to-end call through the gateway
curl -s "http://localhost:3000/v1/customers?page=1&limit=3" | jq
```

If all three pass → containerization is good.
