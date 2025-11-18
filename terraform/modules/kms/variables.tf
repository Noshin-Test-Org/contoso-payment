# KMS Module Variables

variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "keyring_name" {
  type        = string
  description = "Name of the KMS key ring"
}

variable "key_name" {
  type        = string
  description = "Name of the crypto key"
}

variable "location" {
  type        = string
  description = "Location for the key ring"
  default     = "us-central1"
}

variable "rotation_period" {
  type        = string
  description = "Rotation period for the key (e.g., '7776000s' for 90 days)"
  default     = "7776000s" # 90 days
}

variable "algorithm" {
  type        = string
  description = "The algorithm to use for the key"
  default     = "GOOGLE_SYMMETRIC_ENCRYPTION"
}

variable "prevent_destroy" {
  type        = bool
  description = "Prevent Terraform from destroying the key"
  default     = true
}

variable "service_accounts" {
  type        = list(string)
  description = "List of service account emails that can use this key"
  default     = []
}

variable "labels" {
  type        = map(string)
  description = "Labels to apply to the key"
  default     = {}
}

