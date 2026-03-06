terraform {
  required_version = ">= 1.5.0"

  required_providers {
    google     = { source = "hashicorp/google" }
    kubernetes = { source = "hashicorp/kubernetes" }
  }

  backend "gcs" {
    bucket = "terraform-state-rca-e2e-1759949203"
    prefix = "namespaces/uc2-test/terraform.tfstate"
  }
}

provider "google" {
  project = var.gcp_project
  region  = var.gcp_region
}

data "google_client_config" "default" {}

data "google_container_cluster" "gke_cluster" {
  name     = var.gke_cluster_name
  location = var.gke_cluster_location
}

provider "kubernetes" {
  host                   = "https://${data.google_container_cluster.gke_cluster.endpoint}"
  token                  = data.google_client_config.default.access_token
  cluster_ca_certificate = base64decode(data.google_container_cluster.gke_cluster.master_auth[0].cluster_ca_certificate)
}

resource "kubernetes_namespace_v1" "test" {
  metadata {
    name = var.namespace_name
  }
}
