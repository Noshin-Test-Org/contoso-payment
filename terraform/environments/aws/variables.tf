variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "environment" {
  type    = string
  default = "production"
}

variable "app_name" {
  type    = string
  default = "contoso-payment"
}

variable "app_image" {
  type        = string
  description = "Container image (ECR URL with tag)"
}

variable "database_password" {
  type      = string
  sensitive = true
}

variable "enable_monitoring" {
  type    = bool
  default = true
}

variable "pagerduty_integration_key" {
  type      = string
  default   = ""
  sensitive = true
}

# Elasticsearch — already on AWS
variable "elasticsearch_host" {
  type    = string
  default = ""
}

variable "elasticsearch_port" {
  type    = number
  default = 443
}

variable "elasticsearch_user" {
  type      = string
  default   = ""
  sensitive = true
}

variable "elasticsearch_password" {
  type      = string
  default   = ""
  sensitive = true
}

variable "enable_logging" {
  type    = bool
  default = true
}

# EKS
variable "node_instance_type" {
  type    = string
  default = "t3.medium"
}

variable "node_desired_size" {
  type    = number
  default = 2
}

variable "node_min_size" {
  type    = number
  default = 1
}

variable "node_max_size" {
  type    = number
  default = 3
}

# RDS
variable "db_instance_class" {
  type    = string
  default = "db.t3.micro"
}
