# IAM Module Variables

variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "app_name" {
  type        = string
  description = "Application name"
}

variable "service_account_name" {
  type        = string
  description = "GCP service account name"
}

variable "kubernetes_service_account_name" {
  type        = string
  description = "Kubernetes service account name"
}

variable "namespace" {
  type        = string
  description = "Kubernetes namespace"
}

variable "enable_k8s" {
  type        = bool
  description = "Enable Kubernetes service account creation"
  default     = true
}

variable "enable_bigtable" {
  type        = bool
  description = "Enable Bigtable IAM permissions"
  default     = false
}

variable "labels" {
  type        = map(string)
  description = "Labels to apply to all resources"
  default     = {}
}
