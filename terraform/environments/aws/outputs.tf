output "cluster_name" {
  value = module.eks.cluster_name
}

output "cluster_endpoint" {
  value     = module.eks.cluster_endpoint
  sensitive = true
}

output "ecr_repository_url" {
  value = module.ecr.repository_url
}

output "database_endpoint" {
  value = module.rds.endpoint
}

output "kubectl_config_command" {
  value = "aws eks update-kubeconfig --name ${module.eks.cluster_name} --region ${var.aws_region}"
}

output "application_port_forward_command" {
  value = "kubectl port-forward -n ${var.app_name} svc/${local.name_prefix}-app 8080:80"
}

output "monitoring_commands" {
  value = var.enable_monitoring ? {
    grafana      = module.monitoring[0].grafana_port_forward_command
    prometheus   = module.monitoring[0].prometheus_port_forward_command
    alertmanager = module.monitoring[0].alertmanager_port_forward_command
  } : null
}
