# Cloud SQL Module Outputs

output "instance_name" {
  description = "Name of the Cloud SQL instance"
  value       = google_sql_database_instance.instance.name
}

output "connection_name" {
  description = "Connection name for Cloud SQL Proxy"
  value       = google_sql_database_instance.instance.connection_name
}

output "private_ip_address" {
  description = "Private IP address of the instance"
  value       = google_sql_database_instance.instance.private_ip_address
}

output "public_ip_address" {
  description = "Public IP address of the instance"
  value       = google_sql_database_instance.instance.public_ip_address
}

output "database_name" {
  description = "Name of the created database"
  value       = google_sql_database.database.name
}

output "database_user" {
  description = "Database user name"
  value       = google_sql_user.user.name
}

output "database_password" {
  description = "Database user password"
  value       = random_password.db_password.result
  sensitive   = true
}

output "instance_first_ip_address" {
  description = "First IP address of the instance (for backward compatibility)"
  value       = google_sql_database_instance.instance.first_ip_address
}
