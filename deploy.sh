#!/bin/bash
set -e

APP_NAME="contoso-payment"

FORCE_RESTART=false
while getopts ":f" opt; do
  case $opt in
    f) FORCE_RESTART=true ;;
    \?) echo "Unknown flag -$OPTARG"; exit 1 ;;
  esac
done
shift $((OPTIND - 1))

TAG=${1:-latest}
ENV=${2:-staging}

NAMESPACE="${APP_NAME}"
DEPLOYMENT_NAME="${APP_NAME}-${ENV}-app"
PROJECT_ID="ordinal-gear-425404-f7"
REGION="us-central1"
FULL_IMAGE="${REGION}-docker.pkg.dev/${PROJECT_ID}/${APP_NAME}/${APP_NAME}-app:${TAG}"

kubectl set image deployment/"$DEPLOYMENT_NAME" app="$FULL_IMAGE" -n "$NAMESPACE"
kubectl patch deployment "$DEPLOYMENT_NAME" -n "$NAMESPACE" -p '{"spec":{"template":{"spec":{"containers":[{"name":"app","imagePullPolicy":"Always"}]}}}}'
if [[ "$FORCE_RESTART" == "true" ]]; then
  kubectl rollout restart deployment/"$DEPLOYMENT_NAME" -n "$NAMESPACE"
fi
kubectl rollout status deployment/"$DEPLOYMENT_NAME" -n "$NAMESPACE" --timeout=300s

echo "✅ Deployed: $FULL_IMAGE to $NAMESPACE"