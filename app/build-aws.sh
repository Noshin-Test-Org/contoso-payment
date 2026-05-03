#!/bin/bash
set -e

APP_NAME="contoso-payment"
TAG=${1:-latest}
AWS_REGION=${AWS_REGION:-us-east-1}
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REPO="${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/${APP_NAME}"

aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "${AWS_ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

docker build --no-cache --platform linux/amd64 -t "$REPO:$TAG" -f Dockerfile .
docker push "$REPO:$TAG"

echo "✅ Built and pushed: $REPO:$TAG"
