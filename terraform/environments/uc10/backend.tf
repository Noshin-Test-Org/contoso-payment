terraform {
  backend "gcs" {
    bucket = "terraform-state-rca-e2e-1759949203"
    prefix = "environments/uc10/terraform.tfstate"
  }
}
