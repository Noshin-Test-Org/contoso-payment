# Monitoring Module Variables

variable "app_name" {
  type        = string
  description = "Application name for monitoring configuration"
}

variable "app_namespace" {
  type        = string
  description = "Kubernetes namespace where the application is deployed"
}

variable "app_service_name" {
  type        = string
  description = "Kubernetes service name for the application"
}

variable "grafana_admin_password" {
  type        = string
  description = "Admin password for Grafana dashboard"
  default     = "prom-operator"
  sensitive   = true
}

variable "prometheus_retention" {
  type        = string
  description = "Prometheus data retention period"
  default     = "15d"
}

variable "prometheus_storage_size" {
  type        = string
  description = "Storage size for Prometheus data"
  default     = "8Gi"
}

variable "pagerduty_integration_key" {
  type        = string
  description = "PagerDuty integration key for AlertManager"
  default     = ""
  sensitive   = true
}

variable "labels" {
  type        = map(string)
  description = "Common labels to apply to all resources"
  default     = {}
}
