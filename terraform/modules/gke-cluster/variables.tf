# GKE Cluster Module Variables

variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "cluster_name" {
  type        = string
  description = "Name of the GKE cluster"
}

variable "zone" {
  type        = string
  description = "GCP zone for the cluster"
}

variable "gke_config" {
  type = object({
    node_count     = number
    min_node_count = number
    max_node_count = number
    machine_type   = string
    disk_size_gb   = number
    preemptible    = bool
    auto_upgrade   = bool
    auto_repair    = bool
  })
  description = "GKE cluster configuration"
}

variable "labels" {
  type        = map(string)
  description = "Labels to apply to all resources"
  default     = {}
}

variable "authorized_networks" {
  type = list(object({
    cidr_block   = string
    display_name = string
  }))
  description = "List of master authorized networks. If none provided, defaults to 0.0.0.0/0"
  default     = null
}

variable "enable_binary_authorization" {
  type        = bool
  description = "Enable binary authorization for the cluster"
  default     = false
}

variable "enable_filestore_csi" {
  type        = bool
  description = "Enable Filestore CSI driver"
  default     = false
}

variable "maintenance_start_time" {
  type        = string
  description = "Start time for daily maintenance window (HH:MM format)"
  default     = "03:00"
  validation {
    condition     = can(regex("^[0-9]{2}:[0-9]{2}$", var.maintenance_start_time))
    error_message = "Maintenance start time must be in HH:MM format."
  }
}
