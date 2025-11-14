# Outputs for Spanner Module

output "instance_id" {
  description = "The ID of the Spanner instance"
  value       = google_spanner_instance.main.id
}

output "instance_name" {
  description = "The name of the Spanner instance"
  value       = google_spanner_instance.main.name
}

output "instance_state" {
  description = "The current state of the Spanner instance"
  value       = google_spanner_instance.main.state
}

output "database_id" {
  description = "The ID of the Spanner database"
  value       = google_spanner_database.main.id
}

output "database_name" {
  description = "The name of the Spanner database"
  value       = google_spanner_database.main.name
}

output "database_state" {
  description = "The current state of the Spanner database"
  value       = google_spanner_database.main.state
}

output "connection_string" {
  description = "Connection string for the Spanner database"
  value       = "projects/${var.project_id}/instances/${google_spanner_instance.main.name}/databases/${google_spanner_database.main.name}"
}

output "instance_config" {
  description = "The configuration of the Spanner instance"
  value       = google_spanner_instance.main.config
}

