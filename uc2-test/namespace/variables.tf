variable "gcp_project" {
  description = "GCP project ID hosting the GKE cluster."
  type        = string
  default     = "ordinal-gear-425404-f7"
}

variable "gcp_region" {
  description = "GCP region for the Google provider."
  type        = string
  default     = "us-central1"
}

variable "cluster_name" {
  description = "Name of the GKE cluster."
  type        = string
  default     = "rca-e2e-staging-cluster"
}

variable "cluster_location" {
  description = "Zone or region where the GKE cluster is located."
  type        = string
  default     = "us-central1-a"
}

variable "namespace_name" {
  description = "Name of the Kubernetes namespace to create."
  type        = string
  default     = "uc2-test"
}

variable "quota_name" {
  description = "Name of the ResourceQuota object."
  type        = string
  default     = "uc2-test-quota"
}

variable "quota_pods" {
  description = "Maximum number of pods allowed in the namespace."
  type        = string
  default     = "10"
}

variable "quota_requests_cpu" {
  description = "Total CPU requests limit across all pods."
  type        = string
  default     = "8"
}

variable "quota_requests_memory" {
  description = "Total memory requests limit across all pods."
  type        = string
  default     = "16Gi"
}

variable "quota_limits_cpu" {
  description = "Total CPU limits cap across all pods."
  type        = string
  default     = "12"
}

variable "quota_limits_memory" {
  description = "Total memory limits cap across all pods."
  type        = string
  default     = "24Gi"
}
