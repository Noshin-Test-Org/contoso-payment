# Storage Module Outputs

output "bucket_name" {
  description = "Name of the created GCS bucket"
  value       = google_storage_bucket.bucket.name
}

output "bucket_url" {
  description = "GCS bucket URL"
  value       = google_storage_bucket.bucket.url
}

output "bucket_location" {
  description = "GCS bucket location"
  value       = google_storage_bucket.bucket.location
}
