# Libraries and Code Explanation

A detailed walkthrough of every library used and how the code is structured.

---

## 1. Build Tool – Gradle with Kotlin DSL (`build.gradle.kts`)

Both services use **Gradle 9** with the Kotlin DSL for the build script.

```kotlin
plugins {
    java
    id("org.springframework.boot") version "3.4.5"
    id("io.spring.dependency-management") version "1.1.7"
}
```

- **`org.springframework.boot`** – packages the application as an executable fat-JAR (`bootJar` task) and enables the Spring auto-configuration processor.
- **`io.spring.dependency-management`** – imports the Spring Boot BOM (Bill of Materials) so each `spring-boot-starter-*` dependency resolves the correct compatible version without explicit version numbers.

---

## 2. Spring Boot Starters

### 2.1 `spring-boot-starter-web`
Brings in:
- **Embedded Tomcat** – the HTTP server; no external server needed.
- **Spring MVC** – the `@RestController`, `@RequestMapping`, `@GetMapping`, `@PostMapping`, `@PatchMapping`, `@PutMapping`, `@PathVariable`, `@RequestBody`, `@ResponseStatus` annotations used in the controllers.
- **Jackson** – JSON serialisation / deserialisation of request and response bodies.

### 2.2 `spring-boot-starter-data-jpa`
Brings in:
- **Spring Data JPA** – the `JpaRepository` interface. Declaring `interface ProductRepository extends JpaRepository<Product, Long>` gives you `findAll()`, `findById()`, `save()`, `delete()` and derived-query methods like `findBySkuIgnoreCase()` for free.
- **Hibernate** – the JPA implementation that translates Java objects to SQL.
- **HikariCP** – the default JDBC connection pool.

### 2.3 `spring-boot-starter-validation`
Brings in **Hibernate Validator** (the JSR-380 / Bean Validation reference implementation).  
Used with `@Valid` on controller method parameters and annotations such as `@NotBlank`, `@NotNull`, `@DecimalMin`, `@Min` on DTO record fields. Validation errors automatically produce HTTP 400 responses via `MethodArgumentNotValidException`.

### 2.4 `spring-boot-starter-actuator`
Exposes operational HTTP endpoints:

| Endpoint | Use |
|---|---|
| `/actuator/health` | Overall UP/DOWN status |
| `/actuator/health/readiness` | Kubernetes readiness probe target |
| `/actuator/health/liveness` | Kubernetes liveness probe target |
| `/actuator/info` | App metadata (name, version from `application.yml`) |
| `/actuator/metrics` | Micrometer metrics |

Configured in `application.yml`:
```yaml
management:
  endpoints:
    web:
      exposure:
        include: health,info,metrics
  endpoint:
    health:
      probes:
        enabled: true   # activates /readiness and /liveness sub-paths
```

---

## 3. Database Drivers

### 3.1 `org.postgresql:postgresql` (runtime)
The PostgreSQL JDBC driver. It is a `runtimeOnly` dependency because the JDBC API (`javax.sql.DataSource`) is already on the classpath from Spring Data JPA; the driver is just an implementation loaded at runtime.

### 3.2 `com.h2database:h2` (runtime)
H2 is an in-process Java database used:
- **In tests** – `application.yml` in `src/test/resources` does not override the datasource URL, so Spring Boot falls back to the default which resolves to an H2 in-memory database.
- **In local development** – Running `./gradlew bootRun` without setting `SPRING_DATASOURCE_URL` also uses H2 so no external database is needed.

The datasource URL includes `MODE=PostgreSQL` so H2 accepts PostgreSQL-specific SQL syntax.

---

## 4. Application Configuration (`application.yml`)

### catalog-service
```yaml
server:
  port: ${SERVER_PORT:8081}         # env var override, default 8081

spring:
  datasource:
    url: ${SPRING_DATASOURCE_URL:jdbc:h2:mem:catalogdb;MODE=PostgreSQL;...}
    username: ${SPRING_DATASOURCE_USERNAME:sa}
    password: ${SPRING_DATASOURCE_PASSWORD:}
  jpa:
    hibernate:
      ddl-auto: ${SPRING_JPA_HIBERNATE_DDL_AUTO:update}  # 'validate' in Docker/k8s
app:
  seed:
    enabled: ${APP_SEED_ENABLED:true}   # controls SeedDataConfig
```

### order-service
```yaml
catalog:
  service:
    base-url: ${CATALOG_SERVICE_BASE_URL:http://localhost:8081}
```
This value is injected into `OrderProperties` and used by `RestClientConfig` to construct the `RestClient` base URL.

---

## 5. Domain Layer

### 5.1 `@Entity` classes

**`Product`** (catalog-service):
```
id, sku (unique), name, description, price, quantityAvailable, category, active, createdAt, updatedAt
```
`@PrePersist` / `@PreUpdate` JPA lifecycle hooks set the timestamps automatically.

**`PurchaseOrder`** + **`OrderLineItem`** (order-service):
A `PurchaseOrder` contains a `@OneToMany` list of `OrderLineItem` objects. `addLineItem()` sets up the bi-directional link. On delete cascade is set at the SQL level in `01-schema.sql`.

### 5.2 `OrderStatus` enum
```java
public enum OrderStatus { CREATED, CONFIRMED, SHIPPED, DELIVERED, CANCELLED }
```
Currently all programmatically created orders receive `CREATED` status (future state-machine extension point).

---

## 6. Repository Layer

```java
public interface ProductRepository extends JpaRepository<Product, Long> {
    Optional<Product> findBySkuIgnoreCase(String sku);
    boolean existsBySkuIgnoreCase(String sku);
}
```
Spring Data JPA generates the SQL from the method name:  
`findBySkuIgnoreCase` → `SELECT * FROM products WHERE UPPER(sku) = UPPER(?1)`.

---

## 7. Service Layer

### `ProductService` (catalog-service)
- Annotated `@Service @Transactional` – all public methods run in a transaction by default.
- Read-only methods carry `@Transactional(readOnly = true)` which tells Hibernate to skip dirty-checking, improving performance.
- `adjustInventory` applies a signed `quantityDelta`. Negative deltas reduce stock; throws `InsufficientInventoryException` if stock would go below zero.

### `OrderService` (order-service)
- Iterates `request.items()`, calls `catalogClient.getProduct()` to validate, then `catalogClient.reduceInventory()` to decrement stock.
- Calculates line totals and the overall `totalAmount` in-memory before persisting.
- All catalog calls and the database write happen within a single Spring transaction. If any catalog call fails, the whole transaction rolls back (no orphaned order).

---

## 8. HTTP Client – `CatalogClient` (order-service)

Uses **Spring's `RestClient`** (introduced in Spring Framework 6.1 / Spring Boot 3.2), the modern replacement for `RestTemplate`.

```java
catalogRestClient.get()
    .uri("/api/v1/products/{id}", productId)
    .retrieve()
    .onStatus(HttpStatusCode::isError, (req, res) -> {
        throw new OrderCreationException("...");
    })
    .body(CatalogProductResponse.class);
```

`RestClientConfig` builds the `RestClient` bean:
```java
@Bean
RestClient catalogRestClient(OrderProperties props) {
    return RestClient.builder()
        .baseUrl(props.getCatalogServiceBaseUrl())
        .build();
}
```

`OrderProperties` maps the `catalog.service.base-url` YAML key with `@ConfigurationProperties`.

---

## 9. DTO (Data Transfer Object) Layer

DTOs decouple the API contract from the domain model:

| Class | Direction | Purpose |
|---|---|---|
| `ProductRequest` (record) | API → Service | Create / update product |
| `ProductResponse` (record) | Service → API | Return product data |
| `InventoryAdjustmentRequest` (record) | API → Service | `{ "quantityDelta": -2 }` |
| `CreateOrderRequest` (record) | API → Service | New order with items list |
| `OrderItemRequest` (record) | inside CreateOrderRequest | productId + quantity |
| `OrderResponse` (record) | Service → API | Full order with line items |
| `OrderLineResponse` (record) | inside OrderResponse | Per-line details |
| `CatalogProductResponse` (record) | CatalogClient → Service | Product data received from catalog-service |

Using Java **records** for DTOs gives immutability, transparent constructors, and `equals/hashCode/toString` for free.

---

## 10. Exception Handling

Both services have a `GlobalExceptionHandler` annotated with `@RestControllerAdvice`. This interceptor converts domain exceptions to structured HTTP responses:

```java
@ExceptionHandler(ProductNotFoundException.class)
@ResponseStatus(HttpStatus.NOT_FOUND)
public Map<String, String> handleNotFound(ProductNotFoundException ex) {
    return Map.of("error", ex.getMessage());
}
```

| Exception | HTTP status | Service |
|---|---|---|
| `ProductNotFoundException` | 404 | catalog |
| `DuplicateSkuException` | 409 | catalog |
| `InsufficientInventoryException` | 422 | catalog |
| `OrderNotFoundException` | 404 | order |
| `OrderCreationException` | 422 | order |
| `MethodArgumentNotValidException` | 400 | both |

---

## 11. Seed Data (`SeedDataConfig`)

On startup, when `app.seed.enabled=true`, a `CommandLineRunner` bean inserts sample products (phones, laptops, books, shoes) only if the `products` table is empty. This guarantees the system is immediately testable after first boot.

---

## 12. Testing

### `ProductControllerIntegrationTest` (catalog-service)
Uses `@SpringBootTest(webEnvironment = RANDOM_PORT)` + `TestRestTemplate`. The test context loads the full application with H2 in-memory database (`ddl-auto: create-drop` replaces `application.yml` via `src/test/resources/application.yml`). Tests cover CRUD operations and error scenarios.

### `OrderServiceTest` (order-service)
Uses `@ExtendWith(MockitoExtension.class)` (pure unit test). `CatalogClient` and `PurchaseOrderRepository` are mocked with `@Mock`. Tests cover happy path, inactive product, and insufficient stock scenarios.

---

## 13. Docker

### `Dockerfile` (same pattern for both services)
```dockerfile
FROM eclipse-temurin:17-jre
ENV JAVA_TOOL_OPTIONS=""          # disable Target OTEL agent in base image
WORKDIR /app
COPY build/libs/catalog-service-0.0.1-SNAPSHOT.jar app.jar
EXPOSE 8081
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
```

The JAR must be built **before** `docker compose up --build` (see `COMMANDS_COPY_PASTE.md`).

### `docker-compose.yml` (deployment-orchestration)
Key design points:
- `catalog-db` and `order-db` are on separate private networks — they cannot reach each other.
- Both services are on `ecommerce-shared` so `order-service` can reach `catalog-service` by DNS name.
- Database `healthcheck` using `pg_isready` gates the service start via `condition: service_healthy`.
- `SPRING_JPA_HIBERNATE_DDL_AUTO: validate` ensures no accidental schema changes at runtime; schema is owned by the init SQL scripts mounted as a volume.

---

## 14. Kubernetes Manifests

Located in `deployment-orchestration/k8s/base/`.

| File | Contents |
|---|---|
| `namespace.yaml` | `scalable-ecommerce` namespace |
| `app-secrets.yaml` | `Secret` with DB credentials (base64 via `stringData`) |
| `catalog-postgres.yaml` | PostgreSQL Deployment + Service for catalogdb |
| `catalog-postgres-init-configmap.yaml` | ConfigMap mounting `01-schema.sql` as init script |
| `catalog-service.yaml` | catalog-service Deployment + NodePort Service (30081) |
| `order-postgres.yaml` | PostgreSQL Deployment + Service for orderdb |
| `order-postgres-init-configmap.yaml` | ConfigMap mounting `01-schema.sql` as init script |
| `order-service.yaml` | order-service Deployment + NodePort Service (30082) |
| `kustomization.yaml` | Kustomize root listing all resources |

All manifests target the `scalable-ecommerce` namespace. `kubectl apply -k k8s/base` processes `kustomization.yaml` and applies all listed resources in one command.

