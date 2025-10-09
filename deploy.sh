#!/bin/bash
set -e

# Hardcoded values - get these from: cd terraform/environments/staging && terraform output
PROJECT_ID="your-project-id"
REGION="us-central1" 
DB_PASSWORD="your-db-password"
BUCKET_NAME="your-project-id-payment-responses"

TAG=${1:-latest}
NAMESPACE=${2:-rca-e2e}

REGISTRY_URL="${REGION}-docker.pkg.dev/${PROJECT_ID}/rca-e2e"
FULL_IMAGE="${REGISTRY_URL}/rca-e2e-app:${TAG}"

echo "Deploying: $FULL_IMAGE"

# Auth and build
gcloud auth configure-docker "${REGION}-docker.pkg.dev" --quiet
docker build -t "$FULL_IMAGE" .
docker push "$FULL_IMAGE"

# Update k8s secrets
kubectl delete secret app-config -n $NAMESPACE --ignore-not-found
kubectl create secret generic app-config -n $NAMESPACE \
  --from-literal=DB_PASSWORD="$DB_PASSWORD" \
  --from-literal=GCS_BUCKET_NAME="$BUCKET_NAME" \
  --from-literal=GCS_PROJECT_ID="$PROJECT_ID"

# Deploy
kubectl set image deployment/rca-e2e-app app="$FULL_IMAGE" -n $NAMESPACE
kubectl rollout status deployment/rca-e2e-app -n $NAMESPACE --timeout=180s

echo "✅ Deployed: $FULL_IMAGE"
