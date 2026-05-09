# SEZG583 Scalable Services – Assignment Report

## 1. Problem Statement

Design and implement a scalable, independently deployable ecommerce backend using a **microservices architecture**. The system must manage a product catalogue with inventory tracking and accept customer orders. Each service must own its own data store, communicate only through well-defined HTTP APIs, and be deployable as a Docker container or on Kubernetes.

---

## 2. Architecture Overview

```
                        ┌──────────────────────┐
  Consumer / Postman ──►│   catalog-service    │  :8081
                        │  (Spring Boot + PG)  │
                        └──────────┬───────────┘
                                   │  REST (sync)
                                   │  GET /api/v1/products/{id}
                                   │  PATCH /api/v1/products/{id}/inventory
                                   ▼
                        ┌──────────────────────┐
  Consumer / Postman ──►│    order-service     │  :8082
                        │  (Spring Boot + PG)  │
                        └──────────────────────┘
```

### High-level implementation summary (services, modules, classes, and connections)

This solution is implemented as two independent Spring Boot modules under `services/`, with deployment assets under `deployment-orchestration/`.

**Service/module map**
- `services/catalog-service`: product and inventory microservice.
- `services/order-service`: order creation and retrieval microservice.
- `deployment-orchestration`: Docker Compose, Kubernetes manifests, scripts, Postman collection, and runbooks.

**Class/module structure used in both services**
- `controller/`: REST endpoints (`ProductController`, `OrderController`).
- `service/`: business logic (`ProductService`, `OrderService`).
- `repository/`: data access (`ProductRepository`, `PurchaseOrderRepository`).
- `entity/`: JPA models (`Product`, `PurchaseOrder`, `OrderLineItem`, `OrderStatus`).
- `dto/`: request/response contracts (`ProductRequest`, `ProductResponse`, `CreateOrderRequest`, `OrderResponse`, etc.).
- `exception/`: domain exceptions + `GlobalExceptionHandler` for consistent HTTP errors.
- `config/`: service configuration and seed/bootstrap classes (`SeedDataConfig`, `OrderProperties`, `RestClientConfig`).

**Service-to-service connectivity**
- External clients call both services over HTTP.
- `order-service` calls `catalog-service` through `CatalogClient` using Spring `RestClient`:
  - Read product: `GET /api/v1/products/{id}`
  - Reduce inventory: `PATCH /api/v1/products/{id}/inventory`
- Databases are isolated per service (`catalogdb`, `orderdb`) to preserve bounded-context ownership.

**Library/technology summary**
- Runtime framework: Spring Boot 3.4.5.
- API layer: Spring Web + Jackson.
- Validation: Spring Validation / Bean Validation.
- Persistence: Spring Data JPA + Hibernate + PostgreSQL JDBC.
- Observability: Spring Actuator (`health`, `readiness`, `liveness`, `metrics`).
- Build and packaging: Gradle Kotlin DSL + Spring Boot fat JAR.
- Deployment: Docker, Docker Compose, Kubernetes manifests (Minikube-ready).

For deep class-by-class and dependency-level explanation, see `deployment-orchestration/docs/LIBRARIES_AND_CODE_EXPLANATION.md`.

### Microservices

| Service | Responsibility | Port | Database |
|---|---|---|---|
| `catalog-service` | Manage products and inventory | 8081 | `catalogdb` (PostgreSQL) |
| `order-service` | Capture customer orders; call catalog-service | 8082 | `orderdb` (PostgreSQL) |

### Design Decisions

1. **Database-per-service** – Each service has its own PostgreSQL instance. There are no shared tables and no cross-database joins. This is the foundational principle of microservices data ownership.
2. **Synchronous REST communication** – `order-service` calls `catalog-service` using Spring's `RestClient`. The call validates the product and reduces inventory atomically within the order creation transaction (best-effort). A production system would use eventual consistency via messaging (e.g., Kafka), but synchronous REST meets the assignment scope.
3. **Schema-managed by SQL, validated by Hibernate** – DDL lives in `db/init/01-schema.sql` (run by Postgres on first boot). At runtime `SPRING_JPA_HIBERNATE_DDL_AUTO=validate` prevents accidental drift.
4. **Twelve-Factor configuration** – All tuneable values are environment variables with sensible in-process defaults (H2 for local dev, PostgreSQL for Docker/k8s).
5. **Health probes for k8s readiness/liveness** – Spring Actuator exposes `/actuator/health/readiness` and `/actuator/health/liveness` which are used directly by Kubernetes probes.

---

## 3. Service Details

### 3.1 catalog-service

**Domain entities**: `Product` (id, sku, name, description, price, quantityAvailable, category, active, createdAt, updatedAt)

**REST endpoints**:

| Method | Path | Description |
|---|---|---|
| GET | `/api/v1/products` | List all products |
| GET | `/api/v1/products/{id}` | Get product by id |
| GET | `/api/v1/products/sku/{sku}` | Get product by SKU |
| POST | `/api/v1/products` | Create product (returns 201) |
| PUT | `/api/v1/products/{id}` | Replace product |
| PATCH | `/api/v1/products/{id}/inventory` | Adjust inventory by delta |
| GET | `/actuator/health` | Health check |

**Seed data**: On first boot (`APP_SEED_ENABLED=true`) a `SeedDataConfig` bean inserts sample products so the system is immediately testable.

**Error handling (GlobalExceptionHandler)**:
- `ProductNotFoundException` → 404
- `DuplicateSkuException` → 409
- `InsufficientInventoryException` → 422
- Bean validation errors → 400

### 3.2 order-service

**Domain entities**: `PurchaseOrder` (id, customerName, customerEmail, shippingAddress, status, totalAmount, createdAt, updatedAt), `OrderLineItem` (productId, sku, productName, quantity, unitPrice, lineTotal)

**REST endpoints**:

| Method | Path | Description |
|---|---|---|
| POST | `/api/v1/orders` | Create order (returns 201) |
| GET | `/api/v1/orders` | List all orders |
| GET | `/api/v1/orders/{id}` | Get order by id |
| GET | `/actuator/health` | Health check |

**Order creation flow**:
1. Validate request (Bean Validation).
2. For each line item call `catalog-service` `GET /api/v1/products/{id}` – verify active and stock.
3. Call `catalog-service` `PATCH /api/v1/products/{id}/inventory` with `quantityDelta: -qty`.
4. Persist `PurchaseOrder` with status `CREATED` and computed `totalAmount`.

**Error handling (GlobalExceptionHandler)**:
- `OrderNotFoundException` → 404
- `OrderCreationException` → 422 (wraps catalog errors)
- Bean validation errors → 400

---

## 4. Technology Stack

| Technology | Version | Role |
|---|---|---|
| Java | 17 | Language |
| Spring Boot | 3.4.5 | Application framework |
| Spring Data JPA | (BOM) | ORM / repository layer |
| Spring Web (embedded Tomcat) | (BOM) | REST API |
| Spring Validation | (BOM) | Bean validation |
| Spring Actuator | (BOM) | Health and metrics endpoints |
| Hibernate | (BOM) | JPA implementation |
| PostgreSQL JDBC | (BOM) | Production database driver |
| H2 | (BOM) | In-process DB for tests |
| Gradle (Kotlin DSL) | 9.4.1 | Build tool |
| Docker | - | Containerisation |
| Docker Compose | - | Multi-container local orchestration |
| Kubernetes / Minikube | - | Container orchestration (k8s assignment target) |

---

## 5. Deployment Topologies

### 5.1 Local (H2 – zero dependencies)
Run `./gradlew bootRun` inside either service directory. An in-memory H2 database is used automatically.

### 5.2 Docker Compose (PostgreSQL)
From `deployment-orchestration/`:
```
docker compose up --build
```
Both services and their databases start in the correct dependency order with health-check gates.

### 5.3 Kubernetes (Minikube)
```
minikube start
cd deployment-orchestration/scripts
./build-images-minikube.sh          # build images inside minikube Docker daemon
kubectl apply -k ../k8s/base        # apply namespace, secrets, postgres, services
```
NodePort services expose catalog-service on 30081 and order-service on 30082.

---

## 6. Testing Strategy

| Layer | Tool | Location |
|---|---|---|
| Integration (catalog) | Spring Boot Test + H2 + MockMvc | `ProductControllerIntegrationTest` |
| Unit (order) | Spring Boot Test + Mockito | `OrderServiceTest` |

Tests use an H2 in-memory database with `ddl-auto: create-drop` so no external dependency is needed.

Run all tests:
```bash
cd services/catalog-service && ./gradlew test
cd services/order-service   && ./gradlew test
```

---

## 7. Key Design Patterns

| Pattern | Where used |
|---|---|
| Repository pattern | `ProductRepository`, `PurchaseOrderRepository` (Spring Data JPA) |
| DTO (request/response separation) | `ProductRequest`, `ProductResponse`, `CreateOrderRequest`, `OrderResponse` |
| Anti-corruption layer / Client | `CatalogClient` isolates HTTP concerns from domain logic |
| Global exception handler | `GlobalExceptionHandler` in both services (uniform error responses) |
| Seed data on startup | `SeedDataConfig` (catalog-service) |
| Environment-driven config | `application.yml` with `${ENV_VAR:default}` pattern throughout |

---

## 8. Scalability Considerations

- **Horizontal scaling**: Stateless services (no sticky sessions) – replicas can be added by increasing `spec.replicas` in k8s Deployment manifests.
- **Database connection pooling**: HikariCP (default in Spring Boot) manages the pool; pool size tunable via environment variables.
- **Resource limits**: k8s manifests define CPU/memory requests (`100m / 256Mi`) and limits (`500m / 512Mi`) to prevent noisy-neighbour problems.
- **Health gates**: `readinessProbe` prevents traffic from reaching a pod before it is ready; `livenessProbe` restarts pods that become deadlocked.
- **Network isolation**: In Docker Compose, each DB lives on a private network (`catalog-private`, `order-private`). Services communicate over a shared network (`ecommerce-shared`). No DB port is exposed to the outside except for development convenience.

