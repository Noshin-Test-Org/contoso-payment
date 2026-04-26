# Application Module Variables

variable "project_id" {
  type        = string
  description = "GCP project ID — used to fetch cluster credentials for kubectl egress policy apply"
}

variable "zone" {
  type        = string
  description = "GCP zone of the GKE cluster"
}

variable "cluster_name" {
  type        = string
  description = "GKE cluster name"
}

variable "app_name" {
  type        = string
  description = "Name of the application"
}

variable "app_mode" {
  type        = string
  description = "Application mode: 'web' or 'worker'"
  default     = "web"
  validation {
    condition     = contains(["web", "worker"], var.app_mode)
    error_message = "app_mode must be 'web' or 'worker'."
  }
}

variable "namespace" {
  type        = string
  description = "Kubernetes namespace"
}

variable "app_image" {
  type        = string
  description = "Container image for the application"
}

variable "service_name" {
  type        = string
  description = "Service name for the application"
}

variable "service_account_name" {
  type        = string
  description = "Kubernetes service account name"
}

variable "replicas" {
  type        = number
  description = "Number of replicas"
  default     = 1
}

variable "enable_k8s" {
  type        = bool
  description = "Enable Kubernetes resources"
  default     = true
}

variable "db_env" {
  type = object({
    host            = string
    port            = string
    user            = string
    password        = string
    database        = string
    sslmode         = string
    connection_name = string
    pool_size       = number
  })
  description = "Database environment variables"
}

variable "gcs_env" {
  type = object({
    bucket_name     = string
    bucket_location = string
    project_id      = string
  })
  description = "GCS environment variables"
}

variable "common_gcs_env" {
  type = object({
    bucket_name = string
  })
  description = "GCS environment variables sourced from contoso-common remote state"
  default = {
    bucket_name = ""
  }
}

variable "elasticsearch_env" {
  type = object({
    host     = string
    port     = number
    user     = string
    password = string
    index    = string
    enabled  = bool
  })
  description = "Elasticsearch environment configuration"
  default = {
    host     = ""
    port     = 443
    user     = ""
    password = ""
    index    = ""
    enabled  = false
  }
}

variable "pubsub_env" {
  type = object({
    topic_name        = string
    subscription_name = string
    project_id        = string
  })
  description = "Pub/Sub environment variables"
  default = {
    topic_name        = ""
    subscription_name = ""
    project_id        = ""
  }
}

variable "bigtable_env" {
  type = object({
    instance_name = string
    table_name    = string
    project_id    = string
  })
  description = "Bigtable environment variables"
  default = {
    instance_name = ""
    table_name    = ""
    project_id    = ""
  }
}

variable "spanner_env" {
  type = object({
    instance_name = string
    database_name = string
    project_id    = string
  })
  description = "Spanner environment variables"
  default = {
    instance_name = ""
    database_name = ""
    project_id    = ""
  }
}

variable "kms_env" {
  type = object({
    project_id      = string
    location        = string
    keyring_name    = string
    crypto_key_name = string
  })
  description = "KMS environment variables"
  default = {
    project_id      = ""
    location        = "us-central1"
    keyring_name    = ""
    crypto_key_name = ""
  }
}

variable "service_account_key" {
  type        = string
  description = "Service account key JSON for Google Cloud authentication"
  sensitive   = true
}

variable "num_worker_objects" {
  type        = number
  description = "Number of Worker objects to create in worker mode (NUM_WORKER_OBJECTS)"
  default     = 0
}

variable "sardine_block_threshold" {
  type        = number
  description = "Sardine fraud score threshold (0-100) above which payments are blocked"
  default     = 75.0
}

variable "contoso_common_url" {
  type        = string
  description = "Base URL for the contoso-common service (CONTOSO_COMMON_URL)"
  default     = ""
}

variable "contoso_payment_url" {
  type        = string
  description = "Base URL for the contoso-payment app service (CONTOSO_PAYMENT_URL)"
  default     = ""
}

variable "contoso_payment_app_label" {
  type        = string
  description = "Value of the 'app' label on contoso-payment app pods, used for podSelector egress rule on port 8080"
  default     = ""
}

variable "contoso_common_ip" {
  type        = string
  description = "Internal LB IP of contoso-common, added to egress NetworkPolicy on port 80"
  default     = ""
}

# Public Google API edge prefixes (from https://www.gstatic.com/ipranges/goog.json) for
# *.googleapis.com when VPC DNS does not send traffic to restricted.googleapis.com.
# Covers sqladmin (Cloud SQL proxy), oauth2.googleapis.com (ADC token exchange), and
# storage.googleapis.com / other JSON API hosts that resolve to these ranges. Set to []
# when Private Google Access + DNS use only restricted VIPs (199.36.153.*).
variable "googleapis_public_https_cidrs" {
  type        = list(string)
  description = "IPv4 CIDRs allowed for HTTPS to public Google API fronts (sqladmin, oauth2, storage APIs, etc.). Use [] if all googleapis traffic uses restricted.googleapis.com VIPs only."
  default = [
    "74.125.0.0/16",
    "173.194.0.0/16",
    "192.178.0.0/15",
    "142.250.0.0/15",
    "172.217.0.0/16",
    "108.177.0.0/17",
    "209.85.128.0/17",
  ]
}

variable "labels" {
  type        = map(string)
  description = "Labels to apply to all resources"
  default     = {}
}
