variable "app_name" {
  type = string
}

variable "app_namespace" {
  type = string
}

variable "app_service_name" {
  type = string
}

variable "grafana_admin_password" {
  type      = string
  default   = "prom-operator"
  sensitive = true
}

variable "prometheus_retention" {
  type    = string
  default = "15d"
}

variable "prometheus_storage_size" {
  type    = string
  default = "8Gi"
}

variable "pagerduty_integration_key" {
  type      = string
  default   = ""
  sensitive = true
}

variable "labels" {
  type    = map(string)
  default = {}
}
