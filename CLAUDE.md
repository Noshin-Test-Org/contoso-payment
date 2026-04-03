# Claude Code Project Context

## Available CLI Tools

This repository has the following CLI tools available in GitHub Actions workflows with pre-configured credentials:

### gcloud (Google Cloud CLI)
- **Purpose**: Manage GCP resources
- **Connected to**: Project `ordinal-gear-425404-f7`
- **Examples**:
  - `gcloud container clusters list` - List GKE clusters
  - `gcloud compute instances list` - List VMs
  - `gcloud iam service-accounts list` - List service accounts
  - `gcloud projects get-iam-policy ordinal-gear-425404-f7` - View IAM bindings
- **Help**: `gcloud help COMMAND`

### kubectl (Kubernetes CLI)
- **Purpose**: Manage Kubernetes resources
- **Connected to**: `contoso-payment-staging-cluster` in `us-central1-a`
- **Examples**:
  - `kubectl get pods -A` - List all pods
  - `kubectl get deployments -n contoso-payment` - List deployments
  - `kubectl get resourcequota -A` - View resource quotas
  - `kubectl describe pod POD_NAME -n NAMESPACE` - Pod details
- **Help**: `kubectl --help`

### az (Azure CLI)
- **Purpose**: Manage Azure resources
- **Examples**:
  - `az account show` - Show current subscription
  - `az aks list` - List AKS clusters
  - `az role assignment list` - List role assignments
- **Help**: `az --help`

### aws (AWS CLI)
- **Purpose**: Manage AWS resources
- **Examples**:
  - `aws sts get-caller-identity` - Show current identity
  - `aws eks list-clusters` - List EKS clusters
  - `aws iam list-roles` - List IAM roles
- **Help**: `aws help`

### gh (GitHub CLI)
- **Purpose**: Interact with GitHub
- **Examples**:
  - `gh pr view NUMBER` - View PR details
  - `gh api repos/OWNER/REPO` - Call GitHub API
- **Help**: `gh help`

## Code Review Guidelines

When reviewing infrastructure PRs in this repository:

1. **Terraform Changes**: Check what resources are being modified/created/deleted
2. **IAM Changes**: Identify service accounts affected and trace workloads using them
3. **Resource Quotas**: Use `kubectl get resourcequota` to check namespace limits
4. **Live State**: Use CLI tools to compare proposed changes against current infrastructure
5. **Breaking Changes**: Identify any changes that could break running workloads

## Repository Structure

```
terraform/
├── environments/
│   └── staging/          # Staging environment config
├── modules/
│   ├── application/      # K8s application deployment
│   ├── cloud-sql/        # Cloud SQL database
│   ├── gke-cluster/      # GKE cluster config
│   ├── iam/              # IAM and service accounts
│   ├── storage/          # GCS buckets
│   └── ...
app/                      # Application source code
```
