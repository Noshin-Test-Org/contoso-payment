# Local values and computed configurations

locals {
  # Naming convention
  name_prefix = "${var.app_name}-${var.environment}"

  # Common labels for all resources
  common_labels = {
    project     = var.app_name
    environment = var.environment
    managed_by  = "terraform"
    team        = var.team
    cost_center = var.cost_center
  }

  # Resource names
  cluster_name           = "${local.name_prefix}-cluster"
  database_instance_name = "${local.name_prefix}-db"
  bucket_name            = "${local.name_prefix}-bucket"
  service_account_name   = "${local.name_prefix}-sa"

  # Configuration
  database_name = "appdb"
  database_user = "appuser"

  # Elasticsearch
  elasticsearch_index = "${local.name_prefix}-index"

  # Spanner Configuration
  spanner_instance_name = "${local.name_prefix}-spanner"
  spanner_database_name = "payments_db"

  spanner_ddl_statements = [
    "CREATE TABLE payments (id STRING(36) NOT NULL, amount INT64, currency STRING(3), status STRING(20), created_at TIMESTAMP NOT NULL OPTIONS (allow_commit_timestamp=true)) PRIMARY KEY (id)",
    "CREATE INDEX idx_payments_status ON payments(status)",
    "CREATE INDEX idx_payments_created_at ON payments(created_at)"
  ]
}
