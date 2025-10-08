# Monitoring Module Outputs

output "namespace" {
  description = "Kubernetes namespace for monitoring services"
  value       = kubernetes_namespace.monitoring.metadata[0].name
}

output "prometheus_service_name" {
  description = "Prometheus service name"
  value       = "prometheus-stack-kube-prom-prometheus"
}

output "grafana_service_name" {
  description = "Grafana service name"
  value       = "prometheus-stack-grafana"
}

output "alertmanager_service_name" {
  description = "AlertManager service name"
  value       = "prometheus-stack-kube-prom-alertmanager"
}

output "grafana_admin_password" {
  description = "Grafana admin password"
  value       = var.grafana_admin_password
  sensitive   = true
}

# Port-forward commands for easy access
output "grafana_port_forward_command" {
  description = "Command to port-forward to Grafana"
  value       = "kubectl port-forward -n ${kubernetes_namespace.monitoring.metadata[0].name} svc/prometheus-stack-grafana 3000:80"
}

output "prometheus_port_forward_command" {
  description = "Command to port-forward to Prometheus" 
  value       = "kubectl port-forward -n ${kubernetes_namespace.monitoring.metadata[0].name} svc/prometheus-stack-kube-prom-prometheus 9090:9090"
}

output "alertmanager_port_forward_command" {
  description = "Command to port-forward to AlertManager"
  value       = "kubectl port-forward -n ${kubernetes_namespace.monitoring.metadata[0].name} svc/prometheus-stack-kube-prom-alertmanager 9093:9093"
}
