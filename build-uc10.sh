#!/bin/bash
set -e

TAG=${1:-latest}
PROJECT_ID=ordinal-gear-425404-f7
REGION=us-central1
FULL_IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/rca-e2e/uc10-app:${TAG}"

gcloud auth configure-docker "${REGION}-docker.pkg.dev"
docker build --no-cache --platform linux/amd64 -t "$FULL_IMAGE" -f app-uc10/Dockerfile app-uc10/
docker push "$FULL_IMAGE"

echo "✅ Built and pushed: $FULL_IMAGE"
