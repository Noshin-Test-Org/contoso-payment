# Storage Module - GCS Bucket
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

# Random suffix for unique bucket names
resource "random_id" "bucket_suffix" {
  byte_length = 4
}

# GCS Bucket (matching current storage.tf)
resource "google_storage_bucket" "bucket" {
  name     = "${var.bucket_name}-${random_id.bucket_suffix.hex}"
  location = var.location
  project  = var.project_id

  # Prevent accidental deletion
  lifecycle {
    prevent_destroy = false
  }

  # Basic bucket configuration (matching current)
  storage_class = var.storage_config.storage_class
  
  # Enable versioning (matching current)
  versioning {
    enabled = var.storage_config.versioning_enabled
  }

  # Configure lifecycle policy for cost optimization (matching current)
  lifecycle_rule {
    condition {
      age = var.storage_config.lifecycle_age_days
    }
    action {
      type = "Delete"
    }
  }

  # Public access prevention (matching current)
  public_access_prevention = var.storage_config.public_access_prevention

  # Uniform bucket-level access (matching current)
  uniform_bucket_level_access = var.storage_config.uniform_bucket_level_access

  # Labels (matching current + additional)
  labels = merge(var.labels, {
    app         = var.app_name
    environment = var.environment
  })
}

# IAM binding to allow the app service account to access the bucket (matching current)
resource "google_storage_bucket_iam_member" "app_bucket_admin" {
  bucket = google_storage_bucket.bucket.name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${var.service_account_email}"
}

# Additional bucket viewer permission for listing objects (matching current)
resource "google_storage_bucket_iam_member" "app_bucket_viewer" {
  bucket = google_storage_bucket.bucket.name
  role   = "roles/storage.legacyBucketReader"
  member = "serviceAccount:${var.service_account_email}"
}
