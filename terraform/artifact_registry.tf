data "google_project" "current" {}

resource "google_artifact_registry_repository" "rca" {
  location      = var.region
  repository_id = "rca-e2e"
  description   = "RCA E2E app images"
  format        = "DOCKER"
}

# Grant Artifact Registry read to the default compute service account used by GKE nodes
resource "google_project_iam_member" "gke_nodes_ar_reader" {
  project = var.project_id
  role    = "roles/artifactregistry.reader"
  member  = "serviceAccount:${data.google_project.current.number}-compute@developer.gserviceaccount.com"
}
