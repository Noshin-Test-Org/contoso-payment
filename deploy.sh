#!/bin/bash
set -e

TAG=${1:-latest}
ENV=${2:-staging}
NAMESPACE="rca-e2e"
APP_NAME="$NAMESPACE-$ENV-app"
PROJECT_ID="ordinal-gear-425404-f7"
REGION="us-central1"
FULL_IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/rca-e2e/rca-e2e-app:${TAG}"

kubectl set image deployment/"$APP_NAME" app="$FULL_IMAGE" -n "$NAMESPACE"
kubectl patch deployment "$APP_NAME" -n "$NAMESPACE" -p '{"spec":{"template":{"spec":{"containers":[{"name":"app","imagePullPolicy":"Always"}]}}}}'
kubectl rollout status deployment/"$APP_NAME" -n "$NAMESPACE" --timeout=300s

echo "✅ Deployed: $FULL_IMAGE to $NAMESPACE"