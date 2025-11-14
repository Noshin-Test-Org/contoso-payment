# OpenSearch Module - AWS OpenSearch Service
terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

# OpenSearch Domain
resource "aws_opensearch_domain" "domain" {
  domain_name    = var.domain_name
  engine_version = var.engine_version

  # Cluster configuration
  cluster_config {
    instance_type            = var.instance_type
    instance_count           = var.instance_count
    dedicated_master_enabled = var.dedicated_master_enabled
    zone_awareness_enabled   = var.zone_awareness_enabled

    dynamic "zone_awareness_config" {
      for_each = var.zone_awareness_enabled ? [1] : []
      content {
        availability_zone_count = var.availability_zone_count
      }
    }
  }

  # Note: When dedicated_master_enabled is true, AWS requires master_instance_type
  # and master_instance_count to be set via the AWS Console or API directly.
  # The Terraform AWS provider v5.x doesn't support these as direct attributes.
  # If you need dedicated masters, you may need to configure them separately
  # or use a different Terraform provider version.

  # EBS volume configuration
  ebs_options {
    ebs_enabled = var.ebs_enabled
    volume_type = var.ebs_enabled ? var.ebs_volume_type : null
    volume_size = var.ebs_enabled ? var.ebs_volume_size : null
    iops        = var.ebs_enabled && var.ebs_volume_type == "io1" ? var.ebs_iops : null
  }

  # Network configuration (only if VPC is configured)
  dynamic "vpc_options" {
    for_each = length(var.subnet_ids) > 0 && length(var.security_group_ids) > 0 ? [1] : []
    content {
      subnet_ids         = var.subnet_ids
      security_group_ids = var.security_group_ids
    }
  }

  # Access policy - when fine-grained access control is enabled, allow anonymous access
  # Fine-grained access control will handle authentication via username/password
  # When fine-grained access control is disabled, restrict to AWS account
  access_policies = var.access_policies != "" ? var.access_policies : (
    var.advanced_security_enabled ? jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Effect = "Allow"
          Principal = {
            AWS = "*"
          }
          Action   = "es:*"
          Resource = "arn:aws:es:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:domain/${var.domain_name}/*"
        }
      ]
      }) : jsonencode({
      Version = "2012-10-17"
      Statement = [
        {
          Effect = "Allow"
          Principal = {
            AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
          }
          Action   = "es:*"
          Resource = "arn:aws:es:${data.aws_region.current.name}:${data.aws_caller_identity.current.account_id}:domain/${var.domain_name}/*"
        }
      ]
    })
  )

  # Encryption at rest
  encrypt_at_rest {
    enabled    = var.encrypt_at_rest_enabled
    kms_key_id = var.encrypt_at_rest_enabled && var.kms_key_id != "" ? var.kms_key_id : null
  }

  # Node-to-node encryption
  node_to_node_encryption {
    enabled = var.node_to_node_encryption_enabled
  }

  # Domain endpoint options
  domain_endpoint_options {
    enforce_https       = var.enforce_https
    tls_security_policy = var.tls_security_policy
  }

  # Advanced security options
  dynamic "advanced_security_options" {
    for_each = var.advanced_security_enabled ? [1] : []
    content {
      enabled                        = true
      internal_user_database_enabled = var.internal_user_database_enabled
      dynamic "master_user_options" {
        for_each = var.master_user_arn != "" || var.master_user_name != "" ? [1] : []
        content {
          master_user_arn      = var.master_user_arn != "" ? var.master_user_arn : null
          master_user_name     = var.master_user_name != "" ? var.master_user_name : null
          master_user_password = var.master_user_password != "" ? var.master_user_password : null
        }
      }
    }
  }

  # Log publishing options
  dynamic "log_publishing_options" {
    for_each = var.log_publishing_options
    content {
      log_type                 = log_publishing_options.value.log_type
      cloudwatch_log_group_arn = log_publishing_options.value.cloudwatch_log_group_arn
      enabled                  = log_publishing_options.value.enabled
    }
  }

  # Snapshot options
  snapshot_options {
    automated_snapshot_start_hour = var.automated_snapshot_start_hour
  }

  # Tags
  tags = merge(var.tags, {
    Name        = var.domain_name
    App         = var.app_name
    Environment = var.environment
  })

  # Note: deletion_protection variable is kept for documentation purposes
  # Terraform lifecycle.prevent_destroy cannot use variables, so deletion
  # protection must be managed through Terraform state or AWS console
}

# Data sources for current AWS account and region
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

