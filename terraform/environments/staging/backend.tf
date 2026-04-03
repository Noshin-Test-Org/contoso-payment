# Remote State Backend Configuration
# GCS backend for storing Terraform state

terraform {
  backend "gcs" {
    # GCS bucket for storing Terraform state
    bucket = "terraform-state-contoso-payment-1759949203"

    # Path within the bucket for this environment's state
    prefix = "environments/staging/terraform.tfstate"
  }
}
