output "namespace" {
  value = kubernetes_namespace.monitoring.metadata[0].name
}

output "grafana_port_forward_command" {
  value = "kubectl port-forward -n ${kubernetes_namespace.monitoring.metadata[0].name} svc/prometheus-stack-grafana 3000:80"
}

output "prometheus_port_forward_command" {
  value = "kubectl port-forward -n ${kubernetes_namespace.monitoring.metadata[0].name} svc/prometheus-stack-kube-prom-prometheus 9090:9090"
}

output "alertmanager_port_forward_command" {
  value = "kubectl port-forward -n ${kubernetes_namespace.monitoring.metadata[0].name} svc/prometheus-stack-kube-prom-alertmanager 9093:9093"
}
