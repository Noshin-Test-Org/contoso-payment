# OpenSearch Module Variables

variable "domain_name" {
  type        = string
  description = "Name of the OpenSearch domain"
}

variable "engine_version" {
  type        = string
  description = "OpenSearch engine version"
  default     = "OpenSearch_2.11"
}

variable "instance_type" {
  type        = string
  description = "Instance type for OpenSearch data nodes"
  default     = "t3.small.search"
}

variable "instance_count" {
  type        = number
  description = "Number of instances in the cluster"
  default     = 1
  validation {
    condition     = var.instance_count >= 1 && var.instance_count <= 80
    error_message = "Instance count must be between 1 and 80."
  }
}

variable "dedicated_master_enabled" {
  type        = bool
  description = "Enable dedicated master nodes"
  default     = false
}

variable "master_instance_type" {
  type        = string
  description = "Instance type for dedicated master nodes"
  default     = "t3.small.search"
}

variable "master_instance_count" {
  type        = number
  description = "Number of dedicated master nodes"
  default     = 3
  validation {
    condition     = var.master_instance_count == 3 || var.master_instance_count == 5
    error_message = "Master instance count must be 3 or 5."
  }
}

variable "zone_awareness_enabled" {
  type        = bool
  description = "Enable zone awareness for multi-AZ deployment"
  default     = false
}

variable "availability_zone_count" {
  type        = number
  description = "Number of availability zones (2 or 3)"
  default     = 2
  validation {
    condition     = contains([2, 3], var.availability_zone_count)
    error_message = "Availability zone count must be 2 or 3."
  }
}

variable "ebs_enabled" {
  type        = bool
  description = "Enable EBS volumes for data storage"
  default     = true
}

variable "ebs_volume_type" {
  type        = string
  description = "EBS volume type (gp3, gp2, io1, standard)"
  default     = "gp3"
  validation {
    condition     = contains(["gp3", "gp2", "io1", "standard"], var.ebs_volume_type)
    error_message = "EBS volume type must be one of: gp3, gp2, io1, standard."
  }
}

variable "ebs_volume_size" {
  type        = number
  description = "EBS volume size in GB"
  default     = 20
  validation {
    condition     = var.ebs_volume_size >= 20 && var.ebs_volume_size <= 16384
    error_message = "EBS volume size must be between 20 and 16384 GB."
  }
}

variable "ebs_iops" {
  type        = number
  description = "IOPS for io1 volume type"
  default     = 3000
}

variable "subnet_ids" {
  type        = list(string)
  description = "List of subnet IDs for VPC configuration"
  default     = []
}

variable "security_group_ids" {
  type        = list(string)
  description = "List of security group IDs for VPC configuration"
  default     = []
}

variable "access_policies" {
  type        = string
  description = "IAM access policy JSON document (empty string uses default)"
  default     = ""
  sensitive   = true
}

variable "encrypt_at_rest_enabled" {
  type        = bool
  description = "Enable encryption at rest"
  default     = true
}

variable "kms_key_id" {
  type        = string
  description = "KMS key ID for encryption at rest (empty uses default AWS key)"
  default     = ""
}

variable "node_to_node_encryption_enabled" {
  type        = bool
  description = "Enable node-to-node encryption"
  default     = true
}

variable "enforce_https" {
  type        = bool
  description = "Enforce HTTPS for all traffic"
  default     = true
}

variable "tls_security_policy" {
  type        = string
  description = "TLS security policy (Policy-Min-TLS-1-0-2019-07 or Policy-Min-TLS-1-2-2019-07)"
  default     = "Policy-Min-TLS-1-2-2019-07"
  validation {
    condition     = contains(["Policy-Min-TLS-1-0-2019-07", "Policy-Min-TLS-1-2-2019-07"], var.tls_security_policy)
    error_message = "TLS security policy must be one of: Policy-Min-TLS-1-0-2019-07, Policy-Min-TLS-1-2-2019-07."
  }
}

variable "advanced_security_enabled" {
  type        = bool
  description = "Enable fine-grained access control"
  default     = false
}

variable "internal_user_database_enabled" {
  type        = bool
  description = "Enable internal user database (only if advanced_security_enabled is true)"
  default     = false
}

variable "master_user_arn" {
  type        = string
  description = "ARN of the IAM master user (for advanced security)"
  default     = ""
  sensitive   = true
}

variable "master_user_name" {
  type        = string
  description = "Master user name (for advanced security with internal user database)"
  default     = ""
  sensitive   = true
}

variable "master_user_password" {
  type        = string
  description = "Master user password (for advanced security with internal user database)"
  default     = ""
  sensitive   = true
}

variable "log_publishing_options" {
  type = list(object({
    log_type                 = string
    cloudwatch_log_group_arn = string
    enabled                  = bool
  }))
  description = "CloudWatch log publishing options"
  default     = []
}

variable "automated_snapshot_start_hour" {
  type        = number
  description = "Hour in UTC when automated snapshots are taken (0-23)"
  default     = 0
  validation {
    condition     = var.automated_snapshot_start_hour >= 0 && var.automated_snapshot_start_hour <= 23
    error_message = "Automated snapshot start hour must be between 0 and 23."
  }
}

variable "deletion_protection" {
  type        = bool
  description = "Enable deletion protection"
  default     = false
}

variable "app_name" {
  type        = string
  description = "Application name for labeling"
}

variable "environment" {
  type        = string
  description = "Environment name for labeling"
}

variable "tags" {
  type        = map(string)
  description = "Additional tags to apply to resources"
  default     = {}
}

