# Remote State from contoso-common
# Reads shared infrastructure outputs from the contoso-common staging environment

data "terraform_remote_state" "common" {
  backend = "gcs"

  config = {
    bucket = "terraform-state-contoso-common-1759949203"
    prefix = "environments/staging/terraform.tfstate"
  }
}
