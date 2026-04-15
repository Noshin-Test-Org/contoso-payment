# Local values and computed configurations

variable "elasticsearch_egress_cidrs" {
  type        = list(string)
  description = "CIDRs for NetworkPolicy egress to Elasticsearch when enable_logging uses a hostname (not a plain IPv4 in elasticsearch_host). Resolve the ES endpoint and list /32s or provider ranges."
  default     = []
}

module "labels" {
  source = "git::https://github.com/xfabric-sec/contoso-common.git//terraform/shared_modules/labels?ref=v1.0.0"

  app_name    = var.app_name
  environment = var.environment
  team        = var.team
  cost_center = var.cost_center
}

locals {
  # Naming convention and labels from shared module
  name_prefix   = module.labels.name_prefix
  common_labels = module.labels.common_labels

  # Resource names
  cluster_name           = "${local.name_prefix}-cluster"
  database_instance_name = "${local.name_prefix}-db"
  bucket_name            = "${local.name_prefix}-bucket"
  service_account_name   = "${local.name_prefix}-sa"

  # Configuration
  database_name = "appdb"
  database_user = "appuser"

  # Elasticsearch
  elasticsearch_index        = "${local.name_prefix}-index"
  elasticsearch_egress_cidrs = var.elasticsearch_egress_cidrs

  # Spanner Configuration
  spanner_instance_name = "${local.name_prefix}-spanner"
  spanner_database_name = "payments_db"

  spanner_ddl_statements = [
    "CREATE TABLE payments (id STRING(36) NOT NULL, amount INT64, currency STRING(3), status STRING(20), created_at TIMESTAMP NOT NULL OPTIONS (allow_commit_timestamp=true)) PRIMARY KEY (id)",
    "CREATE INDEX idx_payments_status ON payments(status)",
    "CREATE INDEX idx_payments_created_at ON payments(created_at)"
  ]
}
