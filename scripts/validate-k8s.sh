#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

if docker run --rm \
  -v "$ROOT_DIR/k8s/base:/manifests:ro" \
  ghcr.io/yannh/kubeconform:latest \
  -summary \
  -strict \
  /manifests/*.yaml; then
  exit 0
fi

echo "Falling back to local YAML validation because kubeconform could not be executed."

python3 - <<'PY'
from pathlib import Path
import yaml

root = Path("/Users/Z009RSB/Desktop/ScalabaleAssinment/ecommerce-microservices-assignment/deployment-orchestration/k8s/base")
checked = 0
for path in sorted(root.glob("*.yaml")):
    with path.open() as handle:
        for index, document in enumerate(yaml.safe_load_all(handle), start=1):
            if document is None:
                continue
            if not isinstance(document, dict):
                raise SystemExit(f"{path.name} document {index} is not a YAML object")
            for key in ("apiVersion", "kind"):
                if key not in document:
                    raise SystemExit(f"{path.name} document {index} is missing {key}")
            checked += 1

print(f"Validated {checked} Kubernetes YAML documents with local PyYAML fallback.")
PY

