# Screenshot Guide – Evidence Collection for Submission

Follow each section in order. Take a screenshot after every numbered step marked **[SCREENSHOT]**.

---

## Setup Checklist

Before starting, ensure:
- [ ] Docker Desktop is running
- [ ] Java 17 is active (`java -version`)
- [ ] The terminal working directory is noted for each section

---

## Section 1 – Test results (local, no Docker)

### 1.1 Run catalog-service tests

```bash
export JAVA_HOME=$(/usr/libexec/java_home -v 17)
cd /Users/Z009RSB/Desktop/ScalabaleAssinment/ecommerce-microservices-assignment/services/catalog-service
./gradlew test
```

**[SCREENSHOT 1]** Terminal showing `BUILD SUCCESSFUL` with test counts (e.g., `X tests completed, 0 failed`).

Open the HTML report:
```bash
open build/reports/tests/test/index.html
```

**[SCREENSHOT 2]** Browser showing the Gradle test report with all tests passing (green).

### 1.2 Run order-service tests

```bash
export JAVA_HOME=$(/usr/libexec/java_home -v 17)
cd /Users/Z009RSB/Desktop/ScalabaleAssinment/ecommerce-microservices-assignment/services/order-service
./gradlew test
```

**[SCREENSHOT 3]** Terminal showing `BUILD SUCCESSFUL` with test counts.

Open the HTML report:
```bash
open build/reports/tests/test/index.html
```

**[SCREENSHOT 4]** Browser showing the order-service Gradle test report with all tests passing.

---

## Section 2 – Docker Compose stack

### 2.1 Build JARs

```bash
export JAVA_HOME=$(/usr/libexec/java_home -v 17)
cd /Users/Z009RSB/Desktop/ScalabaleAssinment/ecommerce-microservices-assignment/services/catalog-service
./gradlew clean bootJar

cd /Users/Z009RSB/Desktop/ScalabaleAssinment/ecommerce-microservices-assignment/services/order-service
./gradlew clean bootJar
```

### 2.2 Start the stack

```bash
cd /Users/Z009RSB/Desktop/ScalabaleAssinment/ecommerce-microservices-assignment/deployment-orchestration
docker compose up --build
```

Wait until you see both:
```
ecommerce-catalog-service  | Started CatalogServiceApplication in ...
ecommerce-order-service    | Started OrderServiceApplication in ...
```

**[SCREENSHOT 5]** Terminal (or Docker Desktop) showing all 4 containers running (`catalog-db`, `order-db`, `catalog-service`, `order-service`).

### 2.3 Health checks

Open a new terminal tab:

```bash
curl -s http://localhost:8081/actuator/health | python3 -m json.tool
```

**[SCREENSHOT 6]** Terminal output showing `{"status": "UP"}` for catalog-service.

```bash
curl -s http://localhost:8082/actuator/health | python3 -m json.tool
```

**[SCREENSHOT 7]** Terminal output showing `{"status": "UP"}` for order-service.

### 2.4 List seeded products

```bash
curl -s http://localhost:8081/api/v1/products | python3 -m json.tool
```

**[SCREENSHOT 8]** Terminal output showing a JSON array of seeded products with names, prices, and quantities.

### 2.5 Create an order

```bash
curl -s -X POST http://localhost:8082/api/v1/orders \
  -H "Content-Type: application/json" \
  -d '{
    "customerName": "Alice Smith",
    "customerEmail": "alice@example.com",
    "shippingAddress": "123 Main Street, Hyderabad, India",
    "items": [{ "productId": 1, "quantity": 2 }]
  }' | python3 -m json.tool
```

**[SCREENSHOT 9]** Terminal output showing the created order JSON (HTTP 201) with `id`, `status: "CREATED"`, `totalAmount`, and `lineItems`.

### 2.6 Verify inventory was reduced

Note the `quantityAvailable` for product 1 before (from Screenshot 8) and after:

```bash
curl -s http://localhost:8081/api/v1/products/1 | python3 -m json.tool
```

**[SCREENSHOT 10]** Terminal output showing `quantityAvailable` reduced by 2 compared to Screenshot 8.

### 2.7 List orders

```bash
curl -s http://localhost:8082/api/v1/orders | python3 -m json.tool
```

**[SCREENSHOT 11]** Terminal output showing the order list including the order created in step 2.5.

### 2.8 Error scenario – insufficient stock

Try to order more than the available stock:

```bash
curl -s -X POST http://localhost:8082/api/v1/orders \
  -H "Content-Type: application/json" \
  -d '{
    "customerName": "Bob Jones",
    "customerEmail": "bob@example.com",
    "shippingAddress": "456 Second Ave, Mumbai, India",
    "items": [{ "productId": 1, "quantity": 9999 }]
  }' | python3 -m json.tool
```

**[SCREENSHOT 12]** Terminal output showing a 422 error response with a message about insufficient stock.

---

## Section 3 – Postman collection (optional but recommended)

1. Open Postman.
2. **File → Import** → select `deployment-orchestration/postman/ecommerce-microservices.postman_collection.json`.
3. Run the collection using the **Collection Runner**.

**[SCREENSHOT 13]** Postman Collection Runner showing all requests with green pass indicators.

---

## Section 4 – Kubernetes on Minikube

### 4.1 Start Minikube and build images

```bash
minikube start --cpus=4 --memory=4096

cd /Users/Z009RSB/Desktop/ScalabaleAssinment/ecommerce-microservices-assignment/deployment-orchestration
bash scripts/build-images-minikube.sh
```

**[SCREENSHOT 14]** Terminal showing `Images built inside the minikube Docker daemon.`

### 4.2 Apply manifests

```bash
kubectl apply -k /Users/Z009RSB/Desktop/ScalabaleAssinment/ecommerce-microservices-assignment/deployment-orchestration/k8s/base
```

**[SCREENSHOT 15]** Terminal showing `namespace/scalable-ecommerce created`, `secret/ecommerce-secrets created`, and all deployments/services created.

### 4.3 Wait for pods

```bash
kubectl get pods -n scalable-ecommerce -w
```

Wait until all pods show `STATUS = Running` and `READY = 1/1`.

**[SCREENSHOT 16]** Terminal showing all pods in `Running` state in the `scalable-ecommerce` namespace.

### 4.4 Access services

```bash
MINIKUBE_IP=$(minikube ip)
echo "Catalog: http://$MINIKUBE_IP:30081"
echo "Order:   http://$MINIKUBE_IP:30082"

curl -s http://$MINIKUBE_IP:30081/actuator/health | python3 -m json.tool
curl -s http://$MINIKUBE_IP:30082/actuator/health | python3 -m json.tool
```

**[SCREENSHOT 17]** Terminal showing both health responses as `{"status": "UP"}` using the Minikube IP.

### 4.5 Create an order on Kubernetes

```bash
MINIKUBE_IP=$(minikube ip)
curl -s -X POST http://$MINIKUBE_IP:30082/api/v1/orders \
  -H "Content-Type: application/json" \
  -d '{
    "customerName": "K8s Test User",
    "customerEmail": "k8s@test.com",
    "shippingAddress": "Minikube Cluster, Local",
    "items": [{ "productId": 1, "quantity": 1 }]
  }' | python3 -m json.tool
```

**[SCREENSHOT 18]** Terminal output showing the order created on Kubernetes with HTTP 201 status.

### 4.6 Show k8s resources (summary)

```bash
kubectl get all -n scalable-ecommerce
```

**[SCREENSHOT 19]** Terminal showing all Deployments, ReplicaSets, Pods, and Services in the `scalable-ecommerce` namespace.

---

## Section 5 – Code walkthrough screenshots (IDE)

Open the project in your IDE and take screenshots of:

**[SCREENSHOT 20]** `catalog-service/src/main/java/.../controller/ProductController.java` – showing the REST endpoints.

**[SCREENSHOT 21]** `order-service/src/main/java/.../service/OrderService.java` – showing the `createOrder` method calling `catalogClient`.

**[SCREENSHOT 22]** `order-service/src/main/java/.../client/CatalogClient.java` – showing the `RestClient` usage.

**[SCREENSHOT 23]** `deployment-orchestration/docker-compose.yml` – showing the multi-service setup with network isolation.

**[SCREENSHOT 24]** `deployment-orchestration/k8s/base/catalog-service.yaml` – showing the Deployment with health probes.

---

## Screenshot Summary Table

| # | Description | Section |
|---|---|---|
| 1 | catalog-service `BUILD SUCCESSFUL` (terminal) | 1.1 |
| 2 | catalog-service test report (browser) | 1.1 |
| 3 | order-service `BUILD SUCCESSFUL` (terminal) | 1.2 |
| 4 | order-service test report (browser) | 1.2 |
| 5 | All 4 Docker containers running | 2.2 |
| 6 | catalog-service health UP | 2.3 |
| 7 | order-service health UP | 2.3 |
| 8 | Seeded product list | 2.4 |
| 9 | Order created (HTTP 201) | 2.5 |
| 10 | Inventory reduced after order | 2.6 |
| 11 | Order list | 2.7 |
| 12 | 422 error – insufficient stock | 2.8 |
| 13 | Postman collection runner pass | 3 |
| 14 | Minikube images built | 4.1 |
| 15 | kubectl apply output | 4.2 |
| 16 | All pods Running in k8s | 4.3 |
| 17 | Services health on Minikube | 4.4 |
| 18 | Order created on k8s | 4.5 |
| 19 | `kubectl get all` output | 4.6 |
| 20 | ProductController.java (IDE) | 5 |
| 21 | OrderService.java (IDE) | 5 |
| 22 | CatalogClient.java (IDE) | 5 |
| 23 | docker-compose.yml (IDE) | 5 |
| 24 | catalog-service.yaml (IDE) | 5 |

