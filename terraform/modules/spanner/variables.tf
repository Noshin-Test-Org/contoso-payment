# Variables for Spanner Module

variable "project_id" {
  description = "The GCP project ID"
  type        = string
}

variable "instance_name" {
  description = "The name of the Spanner instance"
  type        = string
}

variable "display_name" {
  description = "The display name for the Spanner instance (defaults to instance_name)"
  type        = string
  default     = ""
}

variable "instance_config" {
  description = "The instance configuration (e.g., regional-us-central1, nam3 for multi-region)"
  type        = string
  default     = "regional-us-central1"
}

variable "num_nodes" {
  description = "Number of nodes for the Spanner instance (use either num_nodes OR processing_units, not both)"
  type        = number
  default     = 1
  validation {
    condition     = var.num_nodes >= 1
    error_message = "num_nodes must be at least 1"
  }
}

variable "processing_units" {
  description = "Processing units for the Spanner instance (100-5000, in increments of 100). Use instead of num_nodes for smaller/cheaper instances."
  type        = number
  default     = null
  nullable    = true
  validation {
    condition = var.processing_units == null ? true : (
      var.processing_units >= 100 &&
      var.processing_units <= 5000 &&
      var.processing_units % 100 == 0
    )
    error_message = "processing_units must be between 100 and 5000 in increments of 100, or null"
  }
}

variable "database_name" {
  description = "The name of the Spanner database"
  type        = string
}

variable "version_retention_period" {
  description = "Duration to retain versions of data (e.g., '1h', '7d'). Must be between 1 hour and 7 days."
  type        = string
  default     = "1h"
}

variable "deletion_protection" {
  description = "Whether to enable deletion protection for the database"
  type        = bool
  default     = true
}

variable "enable_drop_protection" {
  description = "Whether to enable drop protection for the database"
  type        = bool
  default     = false
}

variable "force_destroy" {
  description = "Whether to allow Terraform to destroy the instance even if it has databases"
  type        = bool
  default     = false
}

variable "ddl_statements" {
  description = "Initial DDL statements to create tables and schemas"
  type        = list(string)
  default     = []
}

variable "service_account_email" {
  description = "Service account email to grant Spanner access permissions"
  type        = string
  default     = ""
}

variable "grant_admin_access" {
  description = "Whether to grant admin access to the service account (for migrations)"
  type        = bool
  default     = false
}

variable "labels" {
  description = "Labels to apply to the Spanner instance"
  type        = map(string)
  default     = {}
}

