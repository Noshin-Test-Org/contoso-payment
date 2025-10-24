# IAM Module Outputs

output "service_account_email" {
  description = "Google Service Account email"
  value       = google_service_account.app_gsa.email
}

output "service_account_name" {
  description = "Google Service Account name"
  value       = google_service_account.app_gsa.name
}

output "kubernetes_service_account_name" {
  description = "Kubernetes Service Account name"
  value       = var.enable_k8s ? kubernetes_service_account.app_ksa[0].metadata[0].name : null
}

output "service_account_key" {
  description = "Service Account key JSON"
  value       = google_service_account_key.app_key.private_key
  sensitive   = true
}
