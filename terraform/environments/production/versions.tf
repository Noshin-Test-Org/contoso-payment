terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "gcs" {
    bucket = "terraform-state-rca-e2e-1759949203"
    prefix = "environments/production/terraform.tfstate"
  }
}
