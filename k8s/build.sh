#!/usr/bin/env bash
# Build all 7 service images directly into Minikube's Docker daemon.
# Run from this directory: ./build.sh
set -euo pipefail

eval "$(minikube docker-env)"

ROOT="$(cd "$(dirname "$0")/../../food-delivery-system" && pwd)"

for svc in customer-service restaurant-service order-service payment-service delivery-service notification-service api-gateway; do
  echo "── building fds/${svc}:local"
  docker build -t "fds/${svc}:local" "${ROOT}/food-delivery-${svc}"
done

echo
echo "✓ Images built into Minikube Docker daemon:"
docker images | grep '^fds/'
