variable "project_id" {
  type = string
}

variable "region" {
  type    = string
  default = "us-central1"
}

variable "zone" {
  type    = string
  default = "us-central1-a"
}

variable "cluster_name" {
  type    = string
  default = "rca-e2e-cluster"
}

variable "es_endpoint" {
  type        = string
  description = "Elasticsearch HTTP endpoint (https://host:port)"
}

variable "es_port" {
  type    = number
  default = 443
}

variable "es_username" {
  type    = string
  default = ""
}

variable "es_password" {
  type      = string
  default   = ""
  sensitive = true
}

variable "db_tier" {
  type    = string
  default = "db-f1-micro"
}

variable "k8s_namespace" {
  type    = string
  default = "rca-e2e"
}

variable "app_image" {
  type        = string
  description = "Container image for the app"
}

variable "enable_k8s" {
  type        = bool
  description = "Enable creation of Kubernetes and Helm resources"
  default     = false
}
