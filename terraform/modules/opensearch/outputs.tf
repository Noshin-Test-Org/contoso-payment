# OpenSearch Module Outputs

output "domain_id" {
  description = "Unique identifier for the OpenSearch domain"
  value       = aws_opensearch_domain.domain.domain_id
}

output "domain_name" {
  description = "Name of the OpenSearch domain"
  value       = aws_opensearch_domain.domain.domain_name
}

output "domain_arn" {
  description = "ARN of the OpenSearch domain"
  value       = aws_opensearch_domain.domain.arn
}

output "domain_endpoint" {
  description = "Domain-specific endpoint used to submit index, search, and data upload requests"
  value       = aws_opensearch_domain.domain.endpoint
}

output "kibana_endpoint" {
  description = "Domain-specific endpoint for Kibana (deprecated, use dashboard_endpoint instead)"
  value       = try(aws_opensearch_domain.domain.dashboard_endpoint, "${aws_opensearch_domain.domain.endpoint}/_plugin/kibana/")
}

output "dashboard_endpoint" {
  description = "Domain-specific endpoint for OpenSearch Dashboards"
  value       = try(aws_opensearch_domain.domain.dashboard_endpoint, "${aws_opensearch_domain.domain.endpoint}/_dashboards")
}

output "domain_id_hash" {
  description = "A unique identifier for the domain"
  value       = aws_opensearch_domain.domain.domain_id
}

