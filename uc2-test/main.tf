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
  project = "ordinal-gear-425404-f7"
  region  = "us-central1"
}

data "google_client_config" "default" {}

data "google_container_cluster" "gke_cluster" {
  name     = "rca-e2e-staging-cluster"
  location = "us-central1-a"
}

provider "kubernetes" {
  host                   = "https://${data.google_container_cluster.gke_cluster.endpoint}"
  token                  = data.google_client_config.default.access_token
  cluster_ca_certificate = base64decode(data.google_container_cluster.gke_cluster.master_auth[0].cluster_ca_certificate)
}

resource "kubernetes_namespace_v1" "test" {
  metadata {
    name = "uc2-test"
  }
}

resource "kubernetes_resource_quota_v1" "test_quota" {
  metadata {
    name      = "uc2-test-quota"
    namespace = kubernetes_namespace_v1.test.metadata[0].name
  }

  spec {
    hard = {
      "pods"            = "10"
      "requests.cpu"    = "8"
      "requests.memory" = "16Gi"
      "limits.cpu"      = "12"
      "limits.memory"   = "24Gi"
    }
  }
}
