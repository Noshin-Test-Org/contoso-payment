# GKE Cluster Module Outputs

output "cluster_name" {
  description = "Name of the created GKE cluster"
  value       = google_container_cluster.cluster.name
}

output "cluster_endpoint" {
  description = "Endpoint for the GKE cluster"
  value       = google_container_cluster.cluster.endpoint
  sensitive   = true
}

output "cluster_ca_certificate" {
  description = "Base64 encoded CA certificate for the GKE cluster"
  value       = google_container_cluster.cluster.master_auth[0].cluster_ca_certificate
  sensitive   = true
}

output "cluster_location" {
  description = "Location (zone) of the GKE cluster"
  value       = google_container_cluster.cluster.location
}

output "node_pool_service_account" {
  description = "Service account used by the node pool"
  value       = google_service_account.node_pool_sa.email
}

output "workload_identity_pool" {
  description = "Workload identity pool for the cluster"
  value       = google_container_cluster.cluster.workload_identity_config[0].workload_pool
}

output "kubectl_config_command" {
  description = "Command to configure kubectl for this cluster"
  value       = "gcloud container clusters get-credentials ${google_container_cluster.cluster.name} --zone ${google_container_cluster.cluster.location} --project ${var.project_id}"
}
