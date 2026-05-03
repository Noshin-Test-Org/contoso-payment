output "endpoint" {
  value = aws_db_instance.main.address
}

output "port" {
  value = tostring(aws_db_instance.main.port)
}

output "database_name" {
  value = aws_db_instance.main.db_name
}

output "database_user" {
  value = aws_db_instance.main.username
}

output "database_password" {
  value     = aws_db_instance.main.password
  sensitive = true
}
