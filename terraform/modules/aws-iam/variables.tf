variable "name_prefix" {
  type = string
}

variable "namespace" {
  type = string
}

variable "service_account_name" {
  type = string
}

variable "oidc_provider_arn" {
  type = string
}

variable "oidc_provider_url" {
  type        = string
  description = "OIDC issuer URL without https:// prefix"
}

variable "labels" {
  type    = map(string)
  default = {}
}
