# RCA E2E Infrastructure

## Usage

### Prerequisites
- Terraform >= 1.5.0
- gcloud CLI configured

### Deploy
```bash
# 1. Configure terraform
cd terraform/environments/staging

# Update the config variables with staging values
cp terraform.tfvars.example terraform.tfvars

# 2. Deploy
terraform init -upgrade
terraform apply
```

### Force deployment after new image is published

This restarts pods and pulls the latest image:
```bash
kubectl rollout restart deployment/rca-e2e-staging-app -n rca-e2e
```

Check the rollout status:
```bash
kubectl rollout status deployment/rca-e2e-staging-app -n rca-e2e
```

Get current deployment info
```bash
kubectl get deployment rca-e2e-staging-app -n rca-e2e
```

### Access Application
```bash
# Get cluster credentials
gcloud container clusters get-credentials rca-e2e-staging-cluster --zone=us-central1-a

# Check status
kubectl get pods -n rca-e2e

# Port forward to application
kubectl port-forward -n rca-e2e svc/rca-e2e-staging-app 8080:80
```

### Access Monitoring UIs
```bash
# Grafana Dashboard (admin/prom-operator)
kubectl port-forward -n monitoring svc/prometheus-stack-grafana 3000:80

# Prometheus Metrics & Targets
kubectl port-forward -n monitoring svc/prometheus-stack-kube-prom-prometheus 9090:9090

# AlertManager
kubectl port-forward -n monitoring svc/prometheus-stack-kube-prom-alertmanager 9093:9093
```

## Configuration Variables

Check the `terraform.tfvars.example` file.

### Cleanup
```bash
terraform destroy
```