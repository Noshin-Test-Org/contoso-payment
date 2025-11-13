# Bigtable Module Variables

variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "instance_name" {
  type        = string
  description = "Bigtable instance name"
}

variable "zone" {
  type        = string
  description = "GCP zone for Bigtable cluster"
}

variable "table_name" {
  type        = string
  description = "Bigtable table name"
  default     = "payments"
}

variable "num_nodes" {
  type        = number
  description = "Number of nodes in the cluster (1-3 for dev, 3+ for prod)"
  default     = 1
}

variable "storage_type" {
  type        = string
  description = "Storage type: SSD or HDD"
  default     = "SSD"
  validation {
    condition     = contains(["SSD", "HDD"], var.storage_type)
    error_message = "Storage type must be either SSD or HDD."
  }
}

variable "column_families" {
  type        = list(string)
  description = "List of column family names"
  default     = ["cf1"]
}

variable "deletion_protection" {
  type        = bool
  description = "Enable deletion protection"
  default     = false
}

variable "service_account_email" {
  type        = string
  description = "Service account email for IAM binding"
}

variable "labels" {
  type        = map(string)
  description = "Labels to apply to resources"
  default     = {}
}

