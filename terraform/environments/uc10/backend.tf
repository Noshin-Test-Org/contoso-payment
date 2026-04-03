terraform {
  backend "gcs" {
    bucket = "terraform-state-contoso-payment-1759949203"
    prefix = "environments/uc10/terraform.tfstate"
  }
}
