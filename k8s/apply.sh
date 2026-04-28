#!/usr/bin/env bash
# Apply all manifests in order. Run from this directory: ./apply.sh
set -euo pipefail

cd "$(dirname "$0")"

# Apply in numeric order so namespace, configs and DBs come up before services
for f in $(ls *.yaml | sort); do
  echo "── applying $f"
  kubectl apply -f "$f"
done

echo
echo "── waiting for DBs to be ready"
kubectl -n food-delivery rollout status statefulset/mongo --timeout=120s
kubectl -n food-delivery rollout status statefulset/postgres --timeout=120s

echo
echo "── waiting for services to be ready"
for d in jaeger customer-service restaurant-service order-service payment-service delivery-service notification-service api-gateway; do
  kubectl -n food-delivery rollout status deployment/$d --timeout=120s
done

echo
echo "✓ All workloads ready."
echo
kubectl -n food-delivery get pods -o wide
echo
kubectl -n food-delivery get svc
echo
echo "Gateway URL:  $(minikube service api-gateway -n food-delivery --url)"
echo "Jaeger UI:    $(minikube service jaeger -n food-delivery --url | head -1)"
