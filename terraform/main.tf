provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

data "google_client_config" "default" {}

resource "google_container_cluster" "this" {
  name     = var.cluster_name
  location = var.zone

  remove_default_node_pool = true
  initial_node_count       = 1

  networking_mode    = "VPC_NATIVE"
  logging_service    = "logging.googleapis.com/kubernetes"
  monitoring_service = "monitoring.googleapis.com/kubernetes"

  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  ip_allocation_policy {}
}

resource "google_container_node_pool" "default" {
  name       = "default-pool"
  location   = var.zone
  cluster    = google_container_cluster.this.name
  node_count = 1

  node_config {
    machine_type = "e2-standard-2"
    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform",
    ]
    metadata = {
      disable-legacy-endpoints = "true"
    }
    labels = {
      app = "rca-e2e"
    }
  }

  autoscaling {
    min_node_count = 1
    max_node_count = 3
  }
}

provider "kubernetes" {
  host                   = "https://${google_container_cluster.this.endpoint}"
  token                  = data.google_client_config.default.access_token
  cluster_ca_certificate = base64decode(google_container_cluster.this.master_auth[0].cluster_ca_certificate)
}

provider "helm" {
  kubernetes {
    host                   = "https://${google_container_cluster.this.endpoint}"
    token                  = data.google_client_config.default.access_token
    cluster_ca_certificate = base64decode(google_container_cluster.this.master_auth[0].cluster_ca_certificate)
  }
  repository_cache        = "/tmp/helm-cache"
  repository_config_path  = "/tmp/helm-repo-config"
}

# Namespace
resource "kubernetes_namespace" "ns" {
  count = var.enable_k8s ? 1 : 0
  metadata { name = var.k8s_namespace }
}

# Cloud SQL Postgres minimal
resource "random_id" "db_suffix" { byte_length = 2 }

resource "google_sql_database_instance" "pg" {
  name             = "rca-e2e-${random_id.db_suffix.hex}"
  database_version = "POSTGRES_14"
  region           = var.region

  settings {
    tier = var.db_tier
    ip_configuration {
      ipv4_enabled = true
      authorized_networks {
        name  = "all"
        value = "0.0.0.0/0"
      }
    }
    backup_configuration {
      enabled = false
    }
  }
}

resource "google_sql_database" "appdb" {
  name     = "appdb"
  instance = google_sql_database_instance.pg.name
}

resource "random_password" "db_password" {
  length  = 16
  special = true
}

resource "google_sql_user" "app" {
  instance = google_sql_database_instance.pg.name
  name     = "appuser"
  password = random_password.db_password.result
}

# GCP service account for Cloud SQL access
resource "google_service_account" "app_gsa" {
  account_id   = "rca-e2e-app"
  display_name = "RCA E2E App GSA"
}

# Grant Cloud SQL Client role to the GSA
resource "google_project_iam_member" "gsa_cloudsql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.app_gsa.email}"
}

# Grant Cloud SQL Admin role to the GSA for proxy access
resource "google_project_iam_member" "gsa_cloudsql_admin" {
  project = var.project_id
  role    = "roles/cloudsql.admin"
  member  = "serviceAccount:${google_service_account.app_gsa.email}"
}

# KSA annotated to impersonate GSA via Workload Identity
resource "kubernetes_service_account" "app_ksa" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name      = "rca-e2e-app"
    namespace = var.k8s_namespace
    annotations = {
      "iam.gke.io/gcp-service-account" = google_service_account.app_gsa.email
    }
  }
}

# Allow KSA to impersonate the GSA
resource "google_service_account_iam_member" "workload_identity_bind" {
  count              = var.enable_k8s ? 1 : 0
  service_account_id = google_service_account.app_gsa.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[${var.k8s_namespace}/${kubernetes_service_account.app_ksa[0].metadata[0].name}]"
}

# Expose DB connection info as k8s secret (use localhost; proxy sidecar will forward)
resource "kubernetes_secret" "db" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name      = "db-credentials"
    namespace = kubernetes_namespace.ns[0].metadata[0].name
  }
  data = {
    DB_HOST                  = "127.0.0.1"
    DB_PORT                  = "5432"
    DB_USER                  = google_sql_user.app.name
    DB_PASSWORD              = random_password.db_password.result
    DB_NAME                  = google_sql_database.appdb.name
    DB_SSLMODE               = "disable"
    INSTANCE_CONNECTION_NAME = google_sql_database_instance.pg.connection_name
  }
}
