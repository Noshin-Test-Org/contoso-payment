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
  bucket_name            = "${local.name_prefix}-app"
  service_account_name   = "${local.name_prefix}-app"

  # Configuration
  database_name = "appdb"
  database_user = "appuser"
}
