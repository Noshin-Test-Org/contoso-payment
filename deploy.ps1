# PowerShell deploy script for RCA E2E application
$ErrorActionPreference = "Stop"

# Get arguments or use defaults
$APP_NAME = "contoso-payment"
$TAG = if ($args[0]) { $args[0] } else { "latest" }
$ENV = if ($args[1]) { $args[1] } else { "staging" }
$NAMESPACE = $APP_NAME
$PROJECT_ID = "ordinal-gear-425404-f7"
$REGION = "us-central1"
$FULL_IMAGE = "${REGION}-docker.pkg.dev/${PROJECT_ID}/${APP_NAME}/${APP_NAME}-app:${TAG}"

$DEPLOYMENTS = @(
    "${APP_NAME}-${ENV}-app"
    "${APP_NAME}-${ENV}-worker"
)

Write-Host "Deploying: $FULL_IMAGE to $NAMESPACE" -ForegroundColor Cyan

foreach ($DEPLOYMENT_NAME in $DEPLOYMENTS) {
    # Update deployment image
    kubectl set image deployment/$DEPLOYMENT_NAME app=$FULL_IMAGE -n $NAMESPACE

    # Patch deployment to always pull latest image
    kubectl patch deployment $DEPLOYMENT_NAME -n $NAMESPACE -p '{\"spec\":{\"template\":{\"spec\":{\"containers\":[{\"name\":\"app\",\"imagePullPolicy\":\"Always\"}]}}}}'

    # Wait for rollout to complete
    kubectl rollout status deployment/$DEPLOYMENT_NAME -n $NAMESPACE --timeout=300s

    Write-Host "✅ Deployed: $FULL_IMAGE to $DEPLOYMENT_NAME" -ForegroundColor Green
}

