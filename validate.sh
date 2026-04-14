#!/usr/bin/env bash
#
# validate.sh — Validate the Helm templates without deploying.
#
# Usage:
#   ./validate.sh [--with-s3] [--with-pod-identity] [--with-alb] [--production]
#
set -euo pipefail

NAMESPACE="testkube"
RELEASE_NAME="testkube"
CHART="oci://us-east1-docker.pkg.dev/testkube-cloud-372110/testkube/testkube-enterprise"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VALUES_DIR="${SCRIPT_DIR}/values"

# ---- Parse flags ----
USE_S3=false
USE_POD_IDENTITY=false
USE_ALB=false
USE_PRODUCTION=false

for arg in "$@"; do
  case "$arg" in
    --with-s3)            USE_S3=true ;;
    --with-pod-identity)  USE_POD_IDENTITY=true ;;
    --with-alb)           USE_ALB=true ;;
    --production)         USE_PRODUCTION=true ;;
    *)                    echo "Unknown flag: $arg"; exit 1 ;;
  esac
done

if $USE_S3 && $USE_POD_IDENTITY; then
  echo "ERROR: --with-s3 (IRSA) and --with-pod-identity are mutually exclusive." >&2
  exit 1
fi

# ---- Build values file list ----
VALUES_FILES=("-f" "${VALUES_DIR}/base-values.yaml")

if $USE_S3; then
  VALUES_FILES+=("-f" "${VALUES_DIR}/aws-s3-storage.yaml")
fi

if $USE_POD_IDENTITY; then
  VALUES_FILES+=("-f" "${VALUES_DIR}/aws-s3-pod-identity.yaml")
fi

if $USE_ALB; then
  VALUES_FILES+=("-f" "${VALUES_DIR}/aws-ingress-alb.yaml")
fi

if $USE_PRODUCTION; then
  VALUES_FILES+=("-f" "${VALUES_DIR}/production.yaml")
fi

echo "==> Validating Helm templates (dry-run)..."
echo "    Values: ${VALUES_FILES[*]}"
echo ""

helm template \
  --namespace "${NAMESPACE}" \
  "${VALUES_FILES[@]}" \
  "${RELEASE_NAME}" "${CHART}" > /dev/null

echo "==> Template validation passed."
echo ""

echo "==> Running YAML lint on values files..."
for f in "${VALUES_FILES[@]}"; do
  if [[ "$f" == "-f" ]]; then continue; fi
  echo "    Checking: $f"
  if command -v yamllint &>/dev/null; then
    yamllint -d relaxed "$f" || true
  else
    # Fallback: use Python YAML parser
    python3 -c "import yaml; yaml.safe_load(open('$f'))" 2>&1 && echo "      OK" || echo "      FAILED"
  fi
done

echo ""
echo "==> Validation complete."
