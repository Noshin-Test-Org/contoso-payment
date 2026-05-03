# AWS Staging Environment — contoso-payment

provider "aws" {
  region = var.aws_region
}

# EKS auth data for kubernetes/helm providers
data "aws_eks_cluster_auth" "main" {
  name = module.eks.cluster_name
}

provider "kubernetes" {
  host                   = module.eks.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks.cluster_ca_certificate)
  token                  = data.aws_eks_cluster_auth.main.token
}

provider "helm" {
  kubernetes {
    host                   = module.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks.cluster_ca_certificate)
    token                  = data.aws_eks_cluster_auth.main.token
  }
}

# --- Infrastructure ---

module "vpc" {
  source       = "../../modules/aws-vpc"
  name_prefix  = local.name_prefix
  region       = var.aws_region
  cluster_name = local.cluster_name
  tags         = local.common_tags
}

module "eks" {
  source             = "../../modules/aws-eks"
  cluster_name       = local.cluster_name
  private_subnet_ids = module.vpc.private_subnet_ids
  public_subnet_ids  = module.vpc.public_subnet_ids
  node_instance_type = var.node_instance_type
  node_desired_size  = var.node_desired_size
  node_min_size      = var.node_min_size
  node_max_size      = var.node_max_size
  tags               = local.common_tags
}

module "ecr" {
  source          = "../../modules/aws-ecr"
  repository_name = var.app_name
  force_delete    = true
  tags            = local.common_tags
}

module "rds" {
  source                     = "../../modules/aws-rds"
  name_prefix                = local.name_prefix
  vpc_id                     = module.vpc.vpc_id
  private_subnet_ids         = module.vpc.private_subnet_ids
  allowed_security_group_ids = [module.eks.node_security_group_id]
  database_password          = var.database_password
  instance_class             = var.db_instance_class
  tags                       = local.common_tags

  depends_on = [module.vpc]
}

# --- Kubernetes Resources ---

module "iam" {
  source               = "../../modules/aws-iam"
  name_prefix          = local.name_prefix
  namespace            = var.app_name
  service_account_name = "${local.name_prefix}-sa"
  oidc_provider_arn    = module.eks.oidc_provider_arn
  oidc_provider_url    = module.eks.oidc_provider_url
  labels               = local.common_tags

  depends_on = [module.eks]
}

module "application" {
  source               = "../../modules/aws-application"
  app_name             = "${local.name_prefix}-app"
  namespace            = var.app_name
  app_image            = var.app_image
  app_mode             = "web"
  service_name         = "${local.name_prefix}-app"
  service_account_name = module.iam.service_account_name
  replicas             = 3

  db_host     = module.rds.endpoint
  db_port     = module.rds.port
  db_user     = module.rds.database_user
  db_password = module.rds.database_password
  db_name     = module.rds.database_name
  db_sslmode  = "require"

  elasticsearch_host    = var.elasticsearch_host
  elasticsearch_port    = var.elasticsearch_port
  elasticsearch_user    = var.elasticsearch_user
  elasticsearch_password = var.elasticsearch_password
  elasticsearch_index   = "${local.name_prefix}-index"
  elasticsearch_enabled = var.enable_logging

  sardine_block_threshold = 75.0

  labels = local.common_tags

  depends_on = [module.iam, module.rds]
}

module "worker" {
  source               = "../../modules/aws-application"
  app_name             = "${local.name_prefix}-worker"
  namespace            = var.app_name
  app_image            = var.app_image
  app_mode             = "worker"
  service_name         = "${local.name_prefix}-worker"
  service_account_name = module.iam.service_account_name
  replicas             = 2
  num_worker_objects   = 2

  db_host     = module.rds.endpoint
  db_port     = module.rds.port
  db_user     = module.rds.database_user
  db_password = module.rds.database_password
  db_name     = module.rds.database_name
  db_sslmode  = "require"

  elasticsearch_host    = var.elasticsearch_host
  elasticsearch_port    = var.elasticsearch_port
  elasticsearch_user    = var.elasticsearch_user
  elasticsearch_password = var.elasticsearch_password
  elasticsearch_index   = "${local.name_prefix}-index"
  elasticsearch_enabled = var.enable_logging

  labels = local.common_tags

  depends_on = [module.iam, module.rds]
}

module "monitoring" {
  count  = var.enable_monitoring ? 1 : 0
  source = "../../modules/aws-monitoring"

  app_name                  = var.app_name
  app_namespace             = var.app_name
  app_service_name          = "${local.name_prefix}-app"
  pagerduty_integration_key = var.pagerduty_integration_key
  labels                    = local.common_tags

  depends_on = [module.eks, module.application]
}
