# Cloud SQL Module
terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.30"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# Random suffix for unique instance names
resource "random_id" "db_suffix" {
  byte_length = 2
}

# Note: Using existing private services access (default-ip-range)
# The VPC already has private services connection configured

# Cloud SQL Instance
resource "google_sql_database_instance" "instance" {
  name             = "${var.instance_name}-${random_id.db_suffix.hex}"
  database_version = var.db_config.database_version
  region           = var.region

  settings {
    tier              = var.db_config.tier
    availability_type = var.db_config.availability_type
    disk_type         = "PD_SSD"
    disk_autoresize   = true
    user_labels       = var.labels

    # Backup configuration
    backup_configuration {
      enabled = var.db_config.backup_enabled
    }

    # IP configuration
    ip_configuration {
      ipv4_enabled                                  = var.private_network_id == null ? true : false
      private_network                               = var.private_network_id
      enable_private_path_for_google_cloud_services = var.private_network_id != null ? true : false

      # Authorized networks (only used when public IP is enabled)
      dynamic "authorized_networks" {
        for_each = var.private_network_id == null ? var.db_config.authorized_networks : []
        content {
          name  = authorized_networks.value.name
          value = authorized_networks.value.value
        }
      }
    }
  }

  # Deletion protection
  deletion_protection = var.db_config.deletion_protection

  lifecycle {
    prevent_destroy = false # Set to true for production
  }

}

# Database
resource "google_sql_database" "database" {
  name     = var.database_name
  instance = google_sql_database_instance.instance.name

  # Character set and collation for better performance
  charset   = "UTF8"
  collation = "en_US.UTF8"
}

# Database user with provided password
resource "google_sql_user" "user" {
  name     = var.database_user
  instance = google_sql_database_instance.instance.name
  password = var.database_password
  type     = "BUILT_IN"
}
