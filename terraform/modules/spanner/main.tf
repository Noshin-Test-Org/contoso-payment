# Cloud Spanner Instance and Database Configuration
# This module creates a Spanner instance with configurable settings

# Create the Spanner instance
resource "google_spanner_instance" "main" {
  project          = var.project_id
  name             = var.instance_name
  config           = var.instance_config
  display_name     = var.display_name != "" ? var.display_name : var.instance_name
  num_nodes        = var.processing_units == null ? var.num_nodes : null
  processing_units = var.processing_units
  labels           = var.labels

  # Force destroy allows Terraform to delete the instance even if it contains databases
  force_destroy = var.force_destroy
}

# Create the Spanner database
resource "google_spanner_database" "main" {
  instance                 = google_spanner_instance.main.name
  name                     = var.database_name
  version_retention_period = var.version_retention_period
  deletion_protection      = var.deletion_protection
  # database_dialect         = "POSTGRESQL"
  # Enable Point-in-Time Recovery (PITR) if requested
  enable_drop_protection = var.enable_drop_protection

  # Initial DDL statements to create tables/schemas
  ddl = var.ddl_statements
}
