# Bigtable Module Outputs

output "instance_name" {
  description = "Bigtable instance name"
  value       = google_bigtable_instance.instance.name
}

output "table_name" {
  description = "Bigtable table name"
  value       = google_bigtable_table.table.name
}

output "instance_id" {
  description = "Bigtable instance ID"
  value       = google_bigtable_instance.instance.id
}

output "project_id" {
  description = "GCP Project ID"
  value       = var.project_id
}

