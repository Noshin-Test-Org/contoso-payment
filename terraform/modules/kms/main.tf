# KMS Module for Encryption Keys
terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.45"
    }
  }
}

# Create KMS Key Ring
resource "google_kms_key_ring" "main" {
  name     = var.keyring_name
  location = var.location
  project  = var.project_id
}

# Create Crypto Key for encryption
resource "google_kms_crypto_key" "main" {
  name            = var.key_name
  key_ring        = google_kms_key_ring.main.id
  rotation_period = var.rotation_period
  purpose         = "ENCRYPT_DECRYPT"

  lifecycle {
    prevent_destroy = false
  }

  version_template {
    algorithm = var.algorithm
  }

  labels = var.labels
}

# IAM binding for service accounts to use the key
resource "google_kms_crypto_key_iam_member" "encrypter_decrypter" {
  for_each      = toset(var.service_accounts)
  crypto_key_id = google_kms_crypto_key.main.id
  role          = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
  member        = "serviceAccount:${each.value}"
}

