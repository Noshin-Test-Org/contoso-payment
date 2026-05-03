terraform {
  backend "s3" {
    bucket         = "terraform-state-contoso-payment-aws"
    key            = "environments/aws-staging/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "terraform-locks-contoso-payment-aws"
    encrypt        = true
  }
}
