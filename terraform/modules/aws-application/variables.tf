variable "app_name" {
  type = string
}

variable "namespace" {
  type = string
}

variable "app_image" {
  type = string
}

variable "app_mode" {
  type    = string
  default = "web"
  validation {
    condition     = contains(["web", "worker"], var.app_mode)
    error_message = "app_mode must be 'web' or 'worker'."
  }
}

variable "service_name" {
  type = string
}

variable "service_account_name" {
  type = string
}

variable "replicas" {
  type    = number
  default = 1
}

# Database — points directly to RDS endpoint
variable "db_host" {
  type = string
}

variable "db_port" {
  type    = string
  default = "5432"
}

variable "db_user" {
  type = string
}

variable "db_password" {
  type      = string
  sensitive = true
}

variable "db_name" {
  type = string
}

variable "db_sslmode" {
  type    = string
  default = "require"
}

variable "db_pool_size" {
  type    = number
  default = 10
}

# Elasticsearch
variable "elasticsearch_host" {
  type    = string
  default = ""
}

variable "elasticsearch_port" {
  type    = number
  default = 443
}

variable "elasticsearch_user" {
  type      = string
  default   = ""
  sensitive = true
}

variable "elasticsearch_password" {
  type      = string
  default   = ""
  sensitive = true
}

variable "elasticsearch_index" {
  type    = string
  default = ""
}

variable "elasticsearch_enabled" {
  type    = bool
  default = false
}

# Worker config
variable "num_worker_objects" {
  type    = number
  default = 0
}

variable "sardine_block_threshold" {
  type    = number
  default = 75.0
}

variable "contoso_common_url" {
  type    = string
  default = ""
}

variable "contoso_payment_url" {
  type    = string
  default = ""
}

variable "labels" {
  type    = map(string)
  default = {}
}
