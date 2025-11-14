# Core Configuration Variables

variable "project_id" {
  type        = string
  description = "GCP Project ID"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "Project ID must be 6-30 characters, start with lowercase letter, and contain only lowercase letters, numbers, and hyphens."
  }
}

variable "environment" {
  type        = string
  description = "Environment name"
  default     = "staging"
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Environment must be one of: dev, staging, prod."
  }
}

variable "app_name" {
  type        = string
  description = "Application name"
  default     = "rca-e2e"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*[a-z0-9]$", var.app_name))
    error_message = "App name must start with lowercase letter and contain only lowercase letters, numbers, and hyphens."
  }
}

variable "region" {
  type        = string
  description = "GCP region"
  default     = "us-central1"
  validation {
    condition     = can(regex("^[a-z]+-[a-z]+[0-9]$", var.region))
    error_message = "Region must be a valid GCP region format (e.g., us-central1)."
  }
}

variable "zone" {
  type        = string
  description = "GCP zone"
  default     = "us-central1-a"
  validation {
    condition     = can(regex("^[a-z]+-[a-z]+[0-9]-[a-z]$", var.zone))
    error_message = "Zone must be a valid GCP zone format (e.g., us-central1-a)."
  }
}

variable "app_image" {
  type        = string
  description = "Container image for the application"
  validation {
    condition     = can(regex("^[a-z0-9.-]+/[a-z0-9._/-]+:[a-z0-9._-]+$", var.app_image))
    error_message = "App image must be a valid container image reference with registry, repository, and tag."
  }
}

# Team and Cost Configuration

variable "team" {
  type        = string
  description = "Team responsible for the resources"
  default     = "autorca"
}

variable "cost_center" {
  type        = string
  description = "Cost center for billing"
  default     = "engineering"
}

# Feature Flags

variable "enable_k8s" {
  type        = bool
  description = "Enable Kubernetes resources"
  default     = true
}

variable "enable_storage" {
  type        = bool
  description = "Enable storage resources"
  default     = true
}

variable "enable_pubsub" {
  type        = bool
  description = "Enable Pub/Sub resources"
  default     = true
}

variable "enable_monitoring" {
  type        = bool
  description = "Enable monitoring stack (Prometheus, Grafana, AlertManager)"
  default     = true
}

variable "enable_bigtable" {
  type        = bool
  description = "Enable Bigtable resources"
  default     = true
}

variable "pagerduty_integration_key" {
  type        = string
  description = "PagerDuty integration key for AlertManager webhooks"
  default     = ""
  sensitive   = true
}

variable "database_password" {
  description = "Database password for CloudSQL"
  type        = string
  sensitive   = true
}

# Infrastructure Configuration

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

variable "private_network_id" {
  type        = string
  description = "VPC network ID for private IP database connection"
  default     = null
}

variable "storage_config" {
  type = object({
    storage_class               = optional(string, "STANDARD")
    versioning_enabled          = optional(bool, true)
    lifecycle_age_days          = optional(number, 30)
    public_access_prevention    = optional(string, "enforced")
    uniform_bucket_level_access = optional(bool, true)
  })
  description = "GCS bucket configuration"
}

# Elasticsearch Configuration

variable "elasticsearch_host" {
  type        = string
  description = "Elasticsearch host URL"
  default     = ""
}

variable "elasticsearch_port" {
  type        = number
  description = "Elasticsearch port"
  default     = 443
}

variable "elasticsearch_user" {
  type        = string
  description = "Elasticsearch username"
  default     = ""
  sensitive   = true
}

variable "elasticsearch_password" {
  type        = string
  description = "Elasticsearch password"
  default     = ""
  sensitive   = true
}

variable "elasticsearch_index" {
  type        = string
  description = "Elasticsearch index name for logs"
  default     = "rca-e2e-logs"
}

variable "enable_logging" {
  type        = bool
  description = "Enable logging to Elasticsearch"
  default     = true
}

# Bigtable Configuration

variable "bigtable_table_name" {
  type        = string
  description = "Bigtable table name"
  default     = "payments"
}

variable "bigtable_num_nodes" {
  type        = number
  description = "Number of nodes in the Bigtable cluster (1 for dev/staging, 3+ for prod)"
  default     = 1
  validation {
    condition     = var.bigtable_num_nodes >= 1 && var.bigtable_num_nodes <= 30
    error_message = "Number of nodes must be between 1 and 30."
  }
}

variable "bigtable_storage_type" {
  type        = string
  description = "Storage type: SSD or HDD"
  default     = "SSD"
  validation {
    condition     = contains(["SSD", "HDD"], var.bigtable_storage_type)
    error_message = "Storage type must be either SSD or HDD."
  }
}

variable "bigtable_column_families" {
  type        = list(string)
  description = "List of column family names for Bigtable table"
  default     = ["cf1"]
}

variable "bigtable_deletion_protection" {
  type        = bool
  description = "Enable deletion protection for Bigtable instance"
  default     = false
}


# Spanner Configuration

variable "spanner_ddl_statements" {
  type        = list(string)
  description = "List of DDL statements to create tables/schemas in Spanner"
  default     = []
}

variable "spanner_instance_name" {
  type        = string
  description = "Name of the Spanner instance"
  default     = "rca-e2e-spanner-instance"
}

variable "spanner_database_name" {
  type        = string
  description = "Name of the Spanner database"
  default     = "rca-e2e-spanner-database"
}
