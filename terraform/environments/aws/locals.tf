locals {
  name_prefix  = "${var.app_name}-${var.environment}"
  cluster_name = "${local.name_prefix}-cluster"

  common_tags = {
    app         = var.app_name
    environment = var.environment
    managed_by  = "terraform"
  }
}
