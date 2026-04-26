terraform {
  required_version = ">= 1.14.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "gcs" {
    bucket = "terraform-state-contoso-payment-1759949203"
    prefix = "environments/production/terraform.tfstate"
  }
}
