# Environment Outputs

# GKE Cluster Information
output "cluster_name" {
  description = "Name of the GKE cluster"
  value       = var.enable_k8s ? module.gke_cluster[0].cluster_name : null
}

output "cluster_endpoint" {
  description = "GKE cluster endpoint"
  value       = var.enable_k8s ? module.gke_cluster[0].cluster_endpoint : null
  sensitive   = true
}

# Database Information
output "database_instance_name" {
  description = "Cloud SQL instance name"
  value       = module.cloud_sql.instance_name
}

output "database_connection_name" {
  description = "Cloud SQL connection name for proxy"
  value       = module.cloud_sql.connection_name
}

output "database_password" {
  description = "Database password for deployment"
  value       = module.cloud_sql.database_password
  sensitive   = true
}

# Storage Information
output "storage_bucket_name" {
  description = "GCS bucket name"
  value       = var.enable_storage ? module.storage[0].bucket_name : null
}

# Bigtable Information
output "bigtable_instance_name" {
  description = "Bigtable instance name"
  value       = var.enable_bigtable ? module.bigtable[0].instance_name : null
}

output "bigtable_table_name" {
  description = "Bigtable table name"
  value       = var.enable_bigtable ? module.bigtable[0].table_name : null
}

# OpenSearch Information
output "opensearch_domain_name" {
  description = "OpenSearch domain name"
  value       = var.enable_opensearch ? module.opensearch[0].domain_name : null
}

output "opensearch_domain_endpoint" {
  description = "OpenSearch domain endpoint (HTTPS)"
  value       = var.enable_opensearch ? module.opensearch[0].domain_endpoint : null
}

output "opensearch_kibana_endpoint" {
  description = "OpenSearch Kibana dashboard endpoint"
  value       = var.enable_opensearch ? module.opensearch[0].kibana_endpoint : null
}

output "opensearch_domain_arn" {
  description = "OpenSearch domain ARN"
  value       = var.enable_opensearch ? module.opensearch[0].domain_arn : null
}

# Service Account Information
output "service_account_email" {
  description = "Google Service Account email"
  value       = var.enable_k8s ? module.iam[0].service_account_email : null
}

# Application Information
output "application_namespace" {
  description = "Kubernetes namespace for the application"
  value       = var.app_name
}

output "application_service_name" {
  description = "Kubernetes service name"
  value       = var.enable_k8s ? "${local.name_prefix}-app" : null
}

# Useful Commands
output "kubectl_config_command" {
  description = "Command to configure kubectl"
  value       = var.enable_k8s ? "gcloud container clusters get-credentials ${local.cluster_name} --zone ${var.zone} --project ${var.project_id}" : null
}

output "application_port_forward_command" {
  description = "Command to port-forward to the application"
  value       = var.enable_k8s ? "kubectl port-forward -n ${var.app_name} svc/${local.name_prefix}-app 8080:80" : null
}

# Environment Summary
output "environment_summary" {
  description = "Summary of the deployed environment"
  value = {
    project_id   = var.project_id
    environment  = var.environment
    region       = var.region
    zone         = var.zone
    app_name     = var.app_name
    cluster_name = var.enable_k8s ? local.cluster_name : null
    namespace    = var.app_name
    components = {
      gke_cluster = var.enable_k8s
      database    = true
      storage     = var.enable_storage
      pubsub      = var.enable_pubsub
      bigtable    = var.enable_bigtable
      opensearch  = var.enable_opensearch
      monitoring  = var.enable_k8s && var.enable_monitoring
    }
  }
}

# Monitoring Outputs
output "monitoring_namespace" {
  description = "Kubernetes namespace for monitoring services"
  value       = var.enable_k8s && var.enable_monitoring ? module.monitoring[0].namespace : null
}

output "grafana_port_forward_command" {
  description = "Command to port forward to Grafana dashboard"
  value       = var.enable_k8s && var.enable_monitoring ? module.monitoring[0].grafana_port_forward_command : null
}

output "prometheus_port_forward_command" {
  description = "Command to port forward to Prometheus"
  value       = var.enable_k8s && var.enable_monitoring ? module.monitoring[0].prometheus_port_forward_command : null
}

output "alertmanager_port_forward_command" {
  description = "Command to port forward to AlertManager"
  value       = var.enable_k8s && var.enable_monitoring ? module.monitoring[0].alertmanager_port_forward_command : null
}
