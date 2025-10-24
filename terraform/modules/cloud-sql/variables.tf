# Cloud SQL Module Variables

variable "project_id" {
  type        = string
  description = "Google Cloud project ID"
}

variable "instance_name" {
  type        = string
  description = "Name of the Cloud SQL instance"
}

variable "region" {
  type        = string
  description = "GCP region for the Cloud SQL instance"
}

variable "db_config" {
  type = object({
    tier                = string
    database_version    = string
    backup_enabled      = bool
    availability_type   = string
    deletion_protection = bool
    authorized_networks = list(object({
      name  = string
      value = string
    }))
  })
  description = "Cloud SQL database configuration"
}

variable "database_name" {
  type        = string
  description = "Name of the database to create"
}

variable "database_user" {
  type        = string
  description = "Name of the database user to create"
}

variable "private_network_id" {
  type        = string
  description = "VPC network ID for private IP (optional)"
  default     = null
}

variable "require_ssl" {
  type        = bool
  description = "Whether to require SSL connections"
  default     = false
}

variable "database_flags" {
  type = list(object({
    name  = string
    value = string
  }))
  description = "Database flags for performance tuning"
  default = [
    {
      name  = "log_checkpoints"
      value = "on"
    },
    {
      name  = "log_connections"
      value = "on"
    },
    {
      name  = "log_disconnections"
      value = "on"
    }
  ]
}

variable "labels" {
  type        = map(string)
  description = "Labels to apply to all resources"
  default     = {}
}

variable "database_password" {
  type        = string
  description = "Password for the database user"
  sensitive   = true
}
