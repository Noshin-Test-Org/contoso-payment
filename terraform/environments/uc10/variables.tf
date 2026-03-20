variable "project_id" {
  type    = string
  default = "ordinal-gear-425404-f7"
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
  default = "rca-e2e-staging-cluster"
}

variable "app_image" {
  type        = string
  description = "Container image for the uc10 app"
}

# --- Database ---

variable "db_host" {
  type        = string
  description = "Cloud SQL private IP (direct connection, no proxy)"
  default     = "10.27.32.10"
}

variable "db_user" {
  type    = string
  default = "appuser"
}

variable "db_name" {
  type    = string
  default = "appdb"
}

variable "db_password" {
  type      = string
  sensitive = true
}

variable "db_pool_size" {
  type        = number
  description = "Max DB connections per pod (DB_POOL_SIZE)"
  default     = 5
}

# --- Replica counts ---

variable "api_replicas" {
  type    = number
  default = 3
}

variable "worker_replicas" {
  type    = number
  default = 2
}
