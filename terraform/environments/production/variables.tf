variable "aws_region" {
  type        = string
  description = "AWS region"
  default     = "us-east-1"
}

variable "aws_profile" {
  type        = string
  description = "AWS profile name. Leave empty for default or environment credentials."
  default     = ""
}

variable "environment" {
  type        = string
  description = "Environment name"
  default     = "production"
}

variable "app_name" {
  type        = string
  description = "Application or project name"
  default     = "contoso-payment"
}

variable "vpc_cidr" {
  type        = string
  description = "CIDR block for VPC"
  default     = "10.0.0.0/16"
}

variable "team" {
  type        = string
  description = "Team responsible for the resources"
  default     = "platform"
}

variable "cost_center" {
  type        = string
  description = "Cost center for billing"
  default     = "engineering"
}
