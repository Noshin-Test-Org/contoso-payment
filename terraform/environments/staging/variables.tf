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

variable "enable_opensearch" {
  type        = bool
  description = "Enable AWS OpenSearch resources"
  default     = false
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

# AWS Configuration
variable "aws_region" {
  type        = string
  description = "AWS region for OpenSearch"
  default     = "us-east-1"
}

variable "aws_profile" {
  type        = string
  description = "AWS profile name to use (for SSO or named profiles). Leave empty to use default profile or environment variables."
  default     = "dev-us-east-1"
}

# OpenSearch Configuration
variable "opensearch_config" {
  type = object({
    engine_version                  = optional(string, "OpenSearch_2.11")
    instance_type                   = optional(string, "t3.small.search")
    instance_count                  = optional(number, 1)
    dedicated_master_enabled        = optional(bool, false)
    master_instance_type            = optional(string, "t3.small.search")
    master_instance_count           = optional(number, 3)
    zone_awareness_enabled          = optional(bool, false)
    availability_zone_count         = optional(number, 2)
    ebs_enabled                     = optional(bool, true)
    ebs_volume_type                 = optional(string, "gp3")
    ebs_volume_size                 = optional(number, 20)
    ebs_iops                        = optional(number, 3000)
    subnet_ids                      = optional(list(string), [])
    security_group_ids              = optional(list(string), [])
    encrypt_at_rest_enabled         = optional(bool, true)
    kms_key_id                      = optional(string, "")
    node_to_node_encryption_enabled = optional(bool, true)
    enforce_https                   = optional(bool, true)
    tls_security_policy             = optional(string, "Policy-Min-TLS-1-2-2019-07")
    advanced_security_enabled       = optional(bool, false)
    internal_user_database_enabled  = optional(bool, false)
    master_user_arn                 = optional(string, "")
    master_user_name                = optional(string, "")
    master_user_password            = optional(string, "")
    automated_snapshot_start_hour   = optional(number, 0)
    deletion_protection             = optional(bool, false)
  })
  description = "OpenSearch domain configuration"
  default = {
    engine_version                  = "OpenSearch_2.11"
    instance_type                   = "t3.small.search"
    instance_count                  = 1
    dedicated_master_enabled        = false
    master_instance_type            = "t3.small.search"
    master_instance_count           = 3
    zone_awareness_enabled          = false
    availability_zone_count         = 2
    ebs_enabled                     = true
    ebs_volume_type                 = "gp3"
    ebs_volume_size                 = 20
    ebs_iops                        = 3000
    subnet_ids                      = []
    security_group_ids              = []
    encrypt_at_rest_enabled         = true
    kms_key_id                      = ""
    node_to_node_encryption_enabled = true
    enforce_https                   = true
    tls_security_policy             = "Policy-Min-TLS-1-2-2019-07"
    advanced_security_enabled       = false
    internal_user_database_enabled  = false
    master_user_arn                 = ""
    master_user_name                = ""
    master_user_password            = ""
    automated_snapshot_start_hour   = 0
    deletion_protection             = false
  }
  sensitive = true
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
