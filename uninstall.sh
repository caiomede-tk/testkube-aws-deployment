#!/usr/bin/env bash
#
# uninstall.sh — Remove Testkube Enterprise from the cluster.
#
set -euo pipefail

NAMESPACE="testkube"
RELEASE_NAME="testkube"

echo "==> Uninstalling Testkube Enterprise..."
helm uninstall "${RELEASE_NAME}" --namespace "${NAMESPACE}" || true

echo "==> Deleting namespace '${NAMESPACE}'..."
kubectl delete namespace "${NAMESPACE}" --ignore-not-found

echo "==> Done."
