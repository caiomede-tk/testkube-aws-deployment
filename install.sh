#!/usr/bin/env bash
#
# install.sh — Deploy Testkube Enterprise on an existing AWS EKS cluster.
#
# Usage:
#   ./install.sh [--with-s3] [--with-pod-identity] [--with-alb] [--production]
#
# Prerequisites:
#   - kubectl configured for the target EKS cluster
#   - Helm 3+ installed
#   - (optional) cert-manager and NGINX Ingress Controller deployed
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

# ---- Pre-flight checks ----
echo "==> Checking prerequisites..."

if ! command -v kubectl &>/dev/null; then
  echo "ERROR: kubectl not found. Please install kubectl." >&2
  exit 1
fi

if ! command -v helm &>/dev/null; then
  echo "ERROR: helm not found. Please install Helm 3+." >&2
  exit 1
fi

if ! kubectl cluster-info &>/dev/null; then
  echo "ERROR: Cannot connect to Kubernetes cluster. Check your kubeconfig." >&2
  exit 1
fi

echo "==> Creating namespace '${NAMESPACE}' if it does not exist..."
kubectl create namespace "${NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -

# ---- Check for required secrets ----
echo "==> Checking for required Kubernetes secrets..."

if ! kubectl get secret testkube-license -n "${NAMESPACE}" &>/dev/null; then
  echo ""
  echo "WARNING: Secret 'testkube-license' not found in namespace '${NAMESPACE}'."
  echo "  Create it with:"
  echo "    kubectl create secret generic testkube-license \\"
  echo "      --from-literal=LICENSE_KEY=<your-license-key> \\"
  echo "      -n ${NAMESPACE}"
  echo ""
fi

if ! kubectl get secret testkube-master-password -n "${NAMESPACE}" &>/dev/null; then
  echo ""
  echo "WARNING: Secret 'testkube-master-password' not found in namespace '${NAMESPACE}'."
  echo "  Create it with:"
  echo "    kubectl create secret generic testkube-master-password \\"
  echo "      --from-literal=password=\$(openssl rand -base64 48) \\"
  echo "      -n ${NAMESPACE}"
  echo ""
fi

# ---- Install / Upgrade ----
echo "==> Installing Testkube Enterprise..."
echo "    Release:   ${RELEASE_NAME}"
echo "    Namespace: ${NAMESPACE}"
echo "    Values:    ${VALUES_FILES[*]}"
echo ""

helm upgrade --install \
  --create-namespace \
  --namespace "${NAMESPACE}" \
  "${VALUES_FILES[@]}" \
  "${RELEASE_NAME}" "${CHART}"

echo ""
echo "==> Testkube Enterprise deployed successfully."
echo "    Run 'kubectl get pods -n ${NAMESPACE}' to check pod status."
