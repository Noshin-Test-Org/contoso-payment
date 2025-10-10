# Storage Module Variables

variable "bucket_name" {
  type        = string
  description = "Base name for the GCS bucket (will have random suffix)"
}

variable "location" {
  type        = string
  description = "GCS bucket location"
}

variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "app_name" {
  type        = string
  description = "Application name for labeling"
}

variable "environment" {
  type        = string
  description = "Environment name for labeling"
}

variable "service_account_email" {
  type        = string
  description = "Service account email for IAM bindings"
}

variable "storage_config" {
  type = object({
    storage_class               = string
    versioning_enabled          = bool
    lifecycle_age_days          = number
    public_access_prevention    = string
    uniform_bucket_level_access = bool
  })
  description = "Storage configuration object"
}

variable "labels" {
  type        = map(string)
  description = "Labels to apply to all resources"
  default     = {}
}
