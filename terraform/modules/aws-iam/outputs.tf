output "role_arn" {
  value = aws_iam_role.app.arn
}

output "service_account_name" {
  value = kubernetes_service_account.app.metadata[0].name
}
