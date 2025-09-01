# RCA E2E Minimal App on GKE with Cloud SQL, Prometheus, and Elasticsearch

## Prerequisites
- gcloud CLI authenticated and project set: `gcloud config set project <PROJECT_ID>`
- Terraform >= 1.6
- Docker

## Build and Push Image to Artifact Registry
```bash
export PROJECT_ID=ordinal-gear-425404-f7
export REGION=us-central1
# Create repo via Terraform (recommended) or once-off:
# gcloud artifacts repositories create rca-e2e --repository-format=docker --location=$REGION

# Configure Docker to auth with Artifact Registry
gcloud auth configure-docker $REGION-docker.pkg.dev

# Tag, build, push
export IMAGE_TAG=$(date +%Y%m%d-%H%M%S)
export IMAGE_URI="$REGION-docker.pkg.dev/$PROJECT_ID/rca-e2e/rca-e2e-app:$IMAGE_TAG"
docker build -t "$IMAGE_URI" -f app/Dockerfile .
docker push "$IMAGE_URI"
```cd terraform

## Terraform Deploy
```bash
cd terraform
terraform init
terraform apply \
  -var project_id=$PROJECT_ID \
  -var app_image="$IMAGE_URI" \
  -var es_endpoint="https://search-minimal-elasticsearch-fzmawjat3465f2prxmb3ueic4q.us-east-1.es.amazonaws.com" \
  -var es_username="admin" \
  -var es_password="Elastic@Dem0"
```

## Test and Simulate
```bash
# Get kubeconfig
gcloud container clusters get-credentials rca-e2e-cluster --zone us-central1-a
kubectl -n rca-e2e port-forward svc/rca-e2e-app 8080:80 &

curl -s localhost:8080/metrics | grep -E "^db_"
curl -X POST localhost:8080/simulate/db-config-error
curl -X POST localhost:8080/simulate/db-down
```

## Cleanup
```bash
cd terraform
terraform destroy -var project_id=$PROJECT_ID -var app_image="$IMAGE_URI"
```
