provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

data "google_client_config" "default" {}

data "google_container_cluster" "staging" {
  name     = var.cluster_name
  location = var.zone
  project  = var.project_id
}

provider "kubernetes" {
  host                   = "https://${data.google_container_cluster.staging.endpoint}"
  token                  = data.google_client_config.default.access_token
  cluster_ca_certificate = base64decode(data.google_container_cluster.staging.master_auth[0].cluster_ca_certificate)
}
