# PowerShell build script for RCA E2E application
$ErrorActionPreference = "Stop"

# Get tag from first argument or default to "latest"
$APP_NAME = "contoso-payment"
$TAG = if ($args[0]) { $args[0] } else { "latest" }
$PROJECT_ID = "ordinal-gear-425404-f7"
$REGION = "us-central1"
$FULL_IMAGE = "${REGION}-docker.pkg.dev/${PROJECT_ID}/${APP_NAME}/${APP_NAME}-app:${TAG}"

Write-Host "Building image: $FULL_IMAGE" -ForegroundColor Cyan

# Configure Docker authentication
gcloud auth configure-docker "${REGION}-docker.pkg.dev"

# Build Docker image
docker build --no-cache -t $FULL_IMAGE -f app/Dockerfile app/

# Push to registry
docker push $FULL_IMAGE

Write-Host "✅ Built and pushed: $FULL_IMAGE" -ForegroundColor Green

