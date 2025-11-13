# PowerShell deploy script for RCA E2E application
$ErrorActionPreference = "Stop"

# Get arguments or use defaults
$TAG = if ($args[0]) { $args[0] } else { "latest" }
$ENV = if ($args[1]) { $args[1] } else { "staging" }
$NAMESPACE = "rca-e2e"
$APP_NAME = "$NAMESPACE-$ENV-app"
$PROJECT_ID = "ordinal-gear-425404-f7"
$REGION = "us-central1"
$FULL_IMAGE = "${REGION}-docker.pkg.dev/${PROJECT_ID}/rca-e2e/rca-e2e-app:${TAG}"

Write-Host "Deploying: $FULL_IMAGE to $NAMESPACE" -ForegroundColor Cyan

# Update deployment image
kubectl set image deployment/$APP_NAME app=$FULL_IMAGE -n $NAMESPACE

# Patch deployment to always pull latest image
kubectl patch deployment $APP_NAME -n $NAMESPACE -p '{\"spec\":{\"template\":{\"spec\":{\"containers\":[{\"name\":\"app\",\"imagePullPolicy\":\"Always\"}]}}}}'

# Wait for rollout to complete
kubectl rollout status deployment/$APP_NAME -n $NAMESPACE --timeout=300s

Write-Host "✅ Deployed: $FULL_IMAGE to $NAMESPACE" -ForegroundColor Green

