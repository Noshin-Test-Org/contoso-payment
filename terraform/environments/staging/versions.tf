# Terraform and provider version requirements

terraform {
  required_version = ">= 1.14.9"

  required_providers {
    google = {
      source = "hashicorp/google"
      # Same minor as all modules (~> 5.45 => 5.45.x); avoids empty intersection with ~> 5.30.
      version = "~> 5.45"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 3.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.13"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.0"
    }
    external = {
      source  = "hashicorp/external"
      version = "~> 2.0"
    }
  }
}
