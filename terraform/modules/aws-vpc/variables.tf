variable "name_prefix" {
  type = string
}

variable "region" {
  type = string
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "az_count" {
  type    = number
  default = 2
}

variable "cluster_name" {
  type        = string
  description = "EKS cluster name — used for subnet tagging"
}

variable "tags" {
  type    = map(string)
  default = {}
}
