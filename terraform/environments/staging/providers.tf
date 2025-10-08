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
