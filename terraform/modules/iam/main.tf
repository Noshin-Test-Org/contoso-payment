# IAM Module - Service Accounts and Workload Identity
terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.30"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.29"
    }
  }
}

# Create namespace first if it doesn't exist
resource "kubernetes_namespace" "app" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name   = var.namespace
    labels = var.labels
  }
}

# GCP service account for Cloud SQL and GCS access (matching current main.tf)
resource "google_service_account" "app_gsa" {
  account_id   = var.service_account_name
  display_name = "${var.app_name} GSA"
}

# Grant Cloud SQL Client role to the GSA (matching current main.tf)
resource "google_project_iam_member" "gsa_cloudsql_client" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.app_gsa.email}"
}

# Grant Cloud SQL Admin role to the GSA for proxy access (matching current main.tf)
resource "google_project_iam_member" "gsa_cloudsql_admin" {
  project = var.project_id
  role    = "roles/cloudsql.admin"
  member  = "serviceAccount:${google_service_account.app_gsa.email}"
}

# KSA annotated to impersonate GSA via Workload Identity (matching current main.tf)
resource "kubernetes_service_account" "app_ksa" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name      = var.kubernetes_service_account_name
    namespace = var.namespace
    annotations = {
      "iam.gke.io/gcp-service-account" = google_service_account.app_gsa.email
    }
    labels = var.labels
  }

  depends_on = [
    kubernetes_namespace.app,
    google_service_account.app_gsa
  ]
}

# Allow KSA to impersonate the GSA (matching current main.tf)
resource "google_service_account_iam_member" "workload_identity_bind" {
  count              = var.enable_k8s ? 1 : 0
  service_account_id = google_service_account.app_gsa.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[${var.namespace}/${kubernetes_service_account.app_ksa[0].metadata[0].name}]"

  depends_on = [
    google_service_account.app_gsa,
    kubernetes_service_account.app_ksa
  ]
}

# Service Account Key for application authentication
resource "google_service_account_key" "app_key" {
  service_account_id = google_service_account.app_gsa.name

  depends_on = [
    google_service_account.app_gsa,
    google_project_iam_member.gsa_cloudsql_client,
    google_project_iam_member.gsa_cloudsql_admin
  ]
}
