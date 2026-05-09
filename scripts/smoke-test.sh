#!/usr/bin/env bash
set -euo pipefail

CATALOG_BASE_URL="${CATALOG_BASE_URL:-http://localhost:8081}"
ORDER_BASE_URL="${ORDER_BASE_URL:-http://localhost:8082}"

echo "[1/4] Checking catalog health"
curl -fsS "${CATALOG_BASE_URL}/actuator/health" | cat

echo "\n[2/4] Listing products"
curl -fsS "${CATALOG_BASE_URL}/api/v1/products" | cat

echo "\n[3/4] Creating an order"
curl -fsS -X POST "${ORDER_BASE_URL}/api/v1/orders" \
  -H "Content-Type: application/json" \
  -d '{
    "customerName": "Smoke Test User",
    "customerEmail": "smoke@example.com",
    "shippingAddress": "Hyderabad, India",
    "items": [
      {
        "productId": 1,
        "quantity": 1
      }
    ]
  }' | cat

echo "\n[4/4] Listing orders"
curl -fsS "${ORDER_BASE_URL}/api/v1/orders" | cat

echo "\nSmoke test completed successfully."

