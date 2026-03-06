variable "gcp_project" {
  description = "GCP project ID"
  type        = string
}

variable "gcp_region" {
  description = "GCP region"
  type        = string
}

variable "gke_cluster_name" {
  description = "GKE cluster name"
  type        = string
}

variable "gke_cluster_location" {
  description = "GKE cluster location"
  type        = string
}

variable "namespace_name" {
  description = "Kubernetes namespace name"
  type        = string
  default     = "uc2-test"
}
