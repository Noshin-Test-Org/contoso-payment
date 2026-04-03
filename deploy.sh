#!/bin/bash
set -e

APP_NAME="contoso-payment"

TAG=${1:-latest}
ENV=${2:-staging}
NAMESPACE="${APP_NAME}"
DEPLOYMENT_NAME="${APP_NAME}-${ENV}-app"
PROJECT_ID="ordinal-gear-425404-f7"
REGION="us-central1"
FULL_IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/${APP_NAME}/${APP_NAME}-app:${TAG}"

kubectl set image deployment/"$DEPLOYMENT_NAME" app="$FULL_IMAGE" -n "$NAMESPACE"
kubectl patch deployment "$DEPLOYMENT_NAME" -n "$NAMESPACE" -p '{"spec":{"template":{"spec":{"containers":[{"name":"app","imagePullPolicy":"Always"}]}}}}'
kubectl rollout status deployment/"$DEPLOYMENT_NAME" -n "$NAMESPACE" --timeout=300s

echo "✅ Deployed: $FULL_IMAGE to $NAMESPACE"