# Provider configurations

# Google Cloud Provider
provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

# Google Client Config Data Source
data "google_client_config" "default" {}

# Kubernetes Provider (conditional based on enable_k8s flag)
provider "kubernetes" {
  host                   = var.enable_k8s ? "https://${module.gke_cluster[0].cluster_endpoint}" : "https://127.0.0.1"
  token                  = var.enable_k8s ? data.google_client_config.default.access_token : null
  cluster_ca_certificate = var.enable_k8s ? base64decode(module.gke_cluster[0].cluster_ca_certificate) : null
}

# Helm Provider (conditional based on enable_k8s flag)
provider "helm" {
  kubernetes {
    host                   = var.enable_k8s ? "https://${module.gke_cluster[0].cluster_endpoint}" : "https://127.0.0.1"
    token                  = var.enable_k8s ? data.google_client_config.default.access_token : null
    cluster_ca_certificate = var.enable_k8s ? base64decode(module.gke_cluster[0].cluster_ca_certificate) : null
  }
}

# AWS Provider (for OpenSearch)
provider "aws" {
  region  = var.aws_region
  profile = var.aws_profile != "" ? var.aws_profile : null
  # Credentials can be provided via:
  # - AWS profile (recommended for SSO): set aws_profile variable
  # - Environment variables: AWS_ACCESS_KEY_ID and AWS_SECRET_ACCESS_KEY
  # - AWS credentials file (~/.aws/credentials)
  # - IAM role (if running on EC2)
}
