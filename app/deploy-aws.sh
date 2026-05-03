#!/bin/bash
set -e

APP_NAME="contoso-payment"
ENV=${1:-staging}
AWS_REGION=${AWS_REGION:-us-east-1}
NAMESPACE="${APP_NAME}"
CLUSTER_NAME="${APP_NAME}-${ENV}-cluster"

aws eks update-kubeconfig --name "$CLUSTER_NAME" --region "$AWS_REGION"

for DEPLOY in "${APP_NAME}-${ENV}-app" "${APP_NAME}-${ENV}-worker"; do
  kubectl rollout restart deployment/"$DEPLOY" -n "$NAMESPACE"
  kubectl rollout status deployment/"$DEPLOY" -n "$NAMESPACE" --timeout=300s
  echo "✅ Restarted: $DEPLOY"
done
