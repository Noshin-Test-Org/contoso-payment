output "namespace_name" {
  description = "Name of the created Kubernetes namespace."
  value       = kubernetes_namespace_v1.test.metadata[0].name
}

output "quota_name" {
  description = "Name of the created ResourceQuota."
  value       = kubernetes_resource_quota_v1.test_quota.metadata[0].name
}

output "cluster_endpoint" {
  description = "HTTPS endpoint of the GKE cluster."
  value       = "https://${data.google_container_cluster.gke_cluster.endpoint}"
}
