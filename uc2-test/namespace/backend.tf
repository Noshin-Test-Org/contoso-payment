terraform {
  backend "gcs" {
    bucket = "terraform-state-rca-e2e-1759949203"
    prefix = "namespaces/uc2-test/terraform.tfstate"
  }
}
