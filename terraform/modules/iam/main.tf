# IAM Module - Service Accounts and Workload Identity
terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.45"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 3.0"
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

# Grant Storage Object Admin role to the GSA for GCS access
resource "google_project_iam_member" "gsa_storage_object_admin" {
  project = var.project_id
  role    = "roles/storage.objectAdmin"
  member  = "serviceAccount:${google_service_account.app_gsa.email}"
}

# Grant Pub/Sub Publisher role to the GSA for publishing messages
resource "google_project_iam_member" "gsa_pubsub_publisher" {
  project = var.project_id
  role    = "roles/pubsub.publisher"
  member  = "serviceAccount:${google_service_account.app_gsa.email}"
}

# Grant Pub/Sub Subscriber role to the GSA for consuming messages
resource "google_project_iam_member" "gsa_pubsub_subscriber" {
  project = var.project_id
  role    = "roles/pubsub.subscriber"
  member  = "serviceAccount:${google_service_account.app_gsa.email}"
}

# Grant Pub/Sub Viewer role to the GSA for checking topic/subscription existence
resource "google_project_iam_member" "gsa_pubsub_viewer" {
  project = var.project_id
  role    = "roles/pubsub.viewer"
  member  = "serviceAccount:${google_service_account.app_gsa.email}"
}

# Grant Bigtable User role to the GSA for reading/writing data
resource "google_project_iam_member" "gsa_bigtable_user" {
  count   = var.enable_bigtable ? 1 : 0
  project = var.project_id
  role    = "roles/bigtable.user"
  member  = "serviceAccount:${google_service_account.app_gsa.email}"
}

# Grant Spanner Database User role to the GSA for reading/writing data
resource "google_project_iam_member" "gsa_spanner_database_user" {
  project = var.project_id
  role    = "roles/spanner.databaseUser"
  member  = "serviceAccount:${google_service_account.app_gsa.email}"
}

resource "google_project_iam_member" "gsa_cloudkms_crypto_key_encrypter_decrypter" {
  project = var.project_id
  role    = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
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

# K8s RBAC Role for in-cluster monitoring of reconciliation CronJob/Job/Pod status
resource "kubernetes_role" "app_k8s_reader" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name      = "${var.kubernetes_service_account_name}-k8s-reader"
    namespace = var.namespace
  }
  rule {
    api_groups = ["batch"]
    resources  = ["cronjobs"]
    verbs      = ["get"]
  }
  rule {
    api_groups = ["batch"]
    resources  = ["jobs"]
    verbs      = ["get", "list"]
  }
  rule {
    api_groups = [""]
    resources  = ["pods"]
    verbs      = ["get", "list"]
  }

  depends_on = [kubernetes_namespace.app]
}

resource "kubernetes_role_binding" "app_k8s_reader" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name      = "${var.kubernetes_service_account_name}-k8s-reader"
    namespace = var.namespace
  }
  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = kubernetes_role.app_k8s_reader[0].metadata[0].name
  }
  subject {
    kind      = "ServiceAccount"
    name      = kubernetes_service_account.app_ksa[0].metadata[0].name
    namespace = var.namespace
  }
}

# Service Account Key for application authentication
resource "google_service_account_key" "app_key" {
  service_account_id = google_service_account.app_gsa.name

  depends_on = [
    google_service_account.app_gsa,
    google_project_iam_member.gsa_cloudsql_client,
    google_project_iam_member.gsa_cloudsql_admin,
    google_project_iam_member.gsa_storage_object_admin,
    google_project_iam_member.gsa_pubsub_publisher,
    google_project_iam_member.gsa_pubsub_subscriber,
    google_project_iam_member.gsa_pubsub_viewer,
    google_project_iam_member.gsa_bigtable_user,
    google_project_iam_member.gsa_spanner_database_user,
    google_project_iam_member.gsa_cloudkms_crypto_key_encrypter_decrypter,
  ]
}
