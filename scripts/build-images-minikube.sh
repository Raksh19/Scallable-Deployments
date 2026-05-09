#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/../.." && pwd)"

eval "$(minikube docker-env)"

docker build -t catalog-service:1.0.0 "$ROOT_DIR/services/catalog-service"
docker build -t order-service:1.0.0 "$ROOT_DIR/services/order-service"

echo "Images built inside the minikube Docker daemon."

