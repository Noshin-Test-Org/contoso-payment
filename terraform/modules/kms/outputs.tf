# KMS Module Outputs

output "keyring_id" {
  description = "The ID of the key ring"
  value       = google_kms_key_ring.main.id
}

output "keyring_name" {
  description = "The name of the key ring"
  value       = google_kms_key_ring.main.name
}

output "crypto_key_id" {
  description = "The ID of the crypto key"
  value       = google_kms_crypto_key.main.id
}

output "crypto_key_full_name" {
  description = "The full resource name of the crypto key"
  value       = google_kms_crypto_key.main.name
}

output "crypto_key_name" {
  description = "The simple name of the crypto key"
  value       = var.key_name
}

output "crypto_key_self_link" {
  description = "The self link of the crypto key"
  value       = google_kms_crypto_key.main.id
}

