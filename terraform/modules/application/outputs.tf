# Application Module Outputs

output "namespace" {
  description = "Application namespace"
  value       = var.enable_k8s ? kubernetes_namespace.app[0].metadata[0].name : null
}

output "service_name" {
  description = "Application service name"
  value       = var.enable_k8s ? kubernetes_service.app[0].metadata[0].name : null
}

output "deployment_name" {
  description = "Application deployment name"
  value       = var.enable_k8s ? kubernetes_deployment.app[0].metadata[0].name : null
}

output "configmap_name" {
  description = "ConfigMap name"
  value       = var.enable_k8s ? kubernetes_config_map.app_env[0].metadata[0].name : null
}
