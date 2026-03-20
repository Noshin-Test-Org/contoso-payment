# Main resource definitions for RCA E2E Application (Staging Environment)

# GKE Cluster Module
module "gke_cluster" {
  count  = var.enable_k8s ? 1 : 0
  source = "../../modules/gke-cluster"

  project_id   = var.project_id
  cluster_name = local.cluster_name
  zone         = var.zone

  gke_config = var.gke_config

  # Security settings for staging environment
  enable_binary_authorization = false
  maintenance_start_time      = "03:00"

  labels = local.common_labels
}

# Cloud SQL Module  
module "cloud_sql" {
  source = "../../modules/cloud-sql"

  project_id    = var.project_id
  instance_name = local.database_instance_name
  region        = var.region

  db_config = var.db_config

  database_name     = local.database_name
  database_user     = local.database_user
  database_password = var.database_password

  # Enable private IP for enhanced security
  private_network_id = var.private_network_id

  # Staging environment allows non-SSL connections
  require_ssl = false

  labels = local.common_labels
}


# IAM Module
module "iam" {
  count  = var.enable_k8s ? 1 : 0
  source = "../../modules/iam"

  project_id                      = var.project_id
  app_name                        = var.app_name
  service_account_name            = local.service_account_name
  kubernetes_service_account_name = local.service_account_name
  namespace                       = var.app_name
  enable_k8s                      = var.enable_k8s
  enable_bigtable                 = var.enable_bigtable

  labels = local.common_labels

  depends_on = [
    module.gke_cluster,
    module.cloud_sql
  ]
}

# Storage Module
module "storage" {
  count  = var.enable_storage ? 1 : 0
  source = "../../modules/storage"

  bucket_name           = local.bucket_name
  location              = var.region
  project_id            = var.project_id
  app_name              = var.app_name
  environment           = var.environment
  service_account_email = module.iam[0].service_account_email

  storage_config = var.storage_config
  labels         = local.common_labels

  depends_on = [
    module.iam
  ]
}

# Pub/Sub Module
module "pubsub" {
  count  = var.enable_pubsub ? 1 : 0
  source = "../../modules/pubsub"

  project_id            = var.project_id
  topic_name            = "${local.name_prefix}-topic"
  subscription_name     = "${local.name_prefix}-subscription"
  app_name              = var.app_name
  environment           = var.environment
  service_account_email = module.iam[0].service_account_email

  labels = local.common_labels

  depends_on = [
    module.iam
  ]
}

# Bigtable Module
module "bigtable" {
  count  = var.enable_bigtable ? 1 : 0
  source = "../../modules/bigtable"

  project_id            = var.project_id
  instance_name         = "${local.name_prefix}-bt"
  zone                  = var.zone
  table_name            = var.bigtable_table_name
  num_nodes             = var.bigtable_num_nodes
  storage_type          = var.bigtable_storage_type
  column_families       = var.bigtable_column_families
  deletion_protection   = var.bigtable_deletion_protection
  service_account_email = module.iam[0].service_account_email

  labels = local.common_labels

  depends_on = [
    module.iam
  ]
}

# OpenSearch Module
module "opensearch" {
  count  = var.enable_opensearch ? 1 : 0
  source = "../../modules/opensearch"

  domain_name = "${local.name_prefix}-opensearch"
  app_name    = var.app_name
  environment = var.environment

  # OpenSearch configuration
  engine_version                  = var.opensearch_config.engine_version
  instance_type                   = var.opensearch_config.instance_type
  instance_count                  = var.opensearch_config.instance_count
  dedicated_master_enabled        = var.opensearch_config.dedicated_master_enabled
  master_instance_type            = var.opensearch_config.master_instance_type
  master_instance_count           = var.opensearch_config.master_instance_count
  zone_awareness_enabled          = var.opensearch_config.zone_awareness_enabled
  availability_zone_count         = var.opensearch_config.availability_zone_count
  ebs_enabled                     = var.opensearch_config.ebs_enabled
  ebs_volume_type                 = var.opensearch_config.ebs_volume_type
  ebs_volume_size                 = var.opensearch_config.ebs_volume_size
  ebs_iops                        = var.opensearch_config.ebs_iops
  subnet_ids                      = var.opensearch_config.subnet_ids
  security_group_ids              = var.opensearch_config.security_group_ids
  encrypt_at_rest_enabled         = var.opensearch_config.encrypt_at_rest_enabled
  kms_key_id                      = var.opensearch_config.kms_key_id
  node_to_node_encryption_enabled = var.opensearch_config.node_to_node_encryption_enabled
  enforce_https                   = var.opensearch_config.enforce_https
  tls_security_policy             = var.opensearch_config.tls_security_policy
  advanced_security_enabled       = var.opensearch_config.advanced_security_enabled
  internal_user_database_enabled  = var.opensearch_config.internal_user_database_enabled
  master_user_arn                 = var.opensearch_config.master_user_arn
  master_user_name                = var.opensearch_config.master_user_name
  master_user_password            = var.opensearch_config.master_user_password
  automated_snapshot_start_hour   = var.opensearch_config.automated_snapshot_start_hour
  deletion_protection             = var.opensearch_config.deletion_protection

  tags = local.common_labels
}

# Application Module
module "application" {
  count  = var.enable_k8s ? 1 : 0
  source = "../../modules/application"

  app_name             = "${local.name_prefix}-app"
  namespace            = var.app_name
  app_image            = var.app_image
  service_name         = "${local.name_prefix}-app"
  service_account_name = module.iam[0].kubernetes_service_account_name
  replicas             = 3
  enable_k8s           = var.enable_k8s

  # Database environment - using generated values from Cloud SQL module
  db_env = {
    host            = "127.0.0.1"
    port            = "5432"
    user            = module.cloud_sql.database_user
    password        = module.cloud_sql.database_password
    database        = module.cloud_sql.database_name
    sslmode         = "disable"
    connection_name = module.cloud_sql.connection_name
    pool_size       = 5
  }

  # GCS environment - using actual bucket name from storage module
  gcs_env = {
    bucket_name     = var.enable_storage ? module.storage[0].bucket_name : ""
    bucket_location = var.region
    project_id      = var.project_id
  }

  # Pub/Sub environment - using values from pubsub module
  pubsub_env = {
    topic_name        = var.enable_pubsub ? module.pubsub[0].topic_name : ""
    subscription_name = var.enable_pubsub ? module.pubsub[0].subscription_name : ""
    project_id        = var.project_id
  }

  # Bigtable environment - using values from bigtable module
  bigtable_env = {
    instance_name = var.enable_bigtable ? module.bigtable[0].instance_name : ""
    table_name    = var.enable_bigtable ? module.bigtable[0].table_name : ""
    project_id    = var.project_id
  }

  # Spanner environment - using values from spanner module
  spanner_env = {
    instance_name = module.spanner.instance_name
    database_name = module.spanner.database_name
    project_id    = var.project_id
  }

  # KMS environment - using values from kms module
  kms_env = {
    project_id      = var.project_id
    location        = var.region
    keyring_name    = module.kms.keyring_name
    crypto_key_name = module.kms.crypto_key_name
  }

  # Elasticsearch environment - using values from terraform.tfvars
  elasticsearch_env = {
    host     = var.elasticsearch_host
    port     = var.elasticsearch_port
    user     = var.elasticsearch_user
    password = var.elasticsearch_password
    index    = var.elasticsearch_index
    enabled  = var.enable_logging
  }

  service_account_key = module.iam[0].service_account_key

  labels = local.common_labels

  depends_on = [
    module.gke_cluster,
    module.cloud_sql,
    module.iam,
    module.storage,
    module.pubsub,
    module.spanner,
    module.kms
  ]
}

# Worker Application Module
module "worker_application" {
  count  = var.enable_k8s ? 1 : 0
  source = "../../modules/application"

  app_name             = "${local.name_prefix}-worker"
  namespace            = var.app_name
  app_image            = var.app_image
  service_name         = "${local.name_prefix}-worker"
  service_account_name = module.iam[0].kubernetes_service_account_name
  replicas             = 2
  enable_k8s           = var.enable_k8s

  # Same database config and pool_size as the main app
  db_env = {
    host            = "127.0.0.1"
    port            = "5432"
    user            = module.cloud_sql.database_user
    password        = module.cloud_sql.database_password
    database        = module.cloud_sql.database_name
    sslmode         = "disable"
    connection_name = module.cloud_sql.connection_name
    pool_size       = 5
  }

  gcs_env = {
    bucket_name     = var.enable_storage ? module.storage[0].bucket_name : ""
    bucket_location = var.region
    project_id      = var.project_id
  }

  pubsub_env = {
    topic_name        = var.enable_pubsub ? module.pubsub[0].topic_name : ""
    subscription_name = var.enable_pubsub ? module.pubsub[0].subscription_name : ""
    project_id        = var.project_id
  }

  bigtable_env = {
    instance_name = var.enable_bigtable ? module.bigtable[0].instance_name : ""
    table_name    = var.enable_bigtable ? module.bigtable[0].table_name : ""
    project_id    = var.project_id
  }

  spanner_env = {
    instance_name = module.spanner.instance_name
    database_name = module.spanner.database_name
    project_id    = var.project_id
  }

  kms_env = {
    project_id      = var.project_id
    location        = var.region
    keyring_name    = module.kms.keyring_name
    crypto_key_name = module.kms.crypto_key_name
  }

  elasticsearch_env = {
    host     = var.elasticsearch_host
    port     = var.elasticsearch_port
    user     = var.elasticsearch_user
    password = var.elasticsearch_password
    index    = var.elasticsearch_index
    enabled  = var.enable_logging
  }

  service_account_key = module.iam[0].service_account_key

  labels = local.common_labels

  depends_on = [
    module.gke_cluster,
    module.cloud_sql,
    module.iam,
    module.storage,
    module.pubsub,
    module.spanner,
    module.kms
  ]
}

# Monitoring Module
module "monitoring" {
  count  = var.enable_k8s && var.enable_monitoring ? 1 : 0
  source = "../../modules/monitoring"

  app_name         = var.app_name
  app_namespace    = var.app_name
  app_service_name = "${local.name_prefix}-app"

  grafana_admin_password    = "prom-operator"
  prometheus_retention      = "15d"
  prometheus_storage_size   = "8Gi"
  pagerduty_integration_key = var.pagerduty_integration_key

  labels = local.common_labels

  depends_on = [
    module.gke_cluster,
    module.cloud_sql,
    module.iam,
    module.storage,
    module.pubsub,
    module.application,
    module.worker_application
  ]
}

module "kms" {
  source = "../../modules/kms"

  project_id   = var.project_id
  keyring_name = "${local.name_prefix}-keyring"
  key_name     = "spanner-encryption-key"
  location     = var.region

  # Grant access to service account
  service_accounts = [
    module.iam[0].service_account_email
  ]

  labels = local.common_labels

  depends_on = [
    module.iam
  ]
}

module "spanner" {
  source = "../../modules/spanner"

  project_id    = var.project_id
  instance_name = local.spanner_instance_name
  database_name = local.spanner_database_name

  ddl_statements   = local.spanner_ddl_statements
  processing_units = 100

  # Allow deletion for cleanup
  deletion_protection = false
  force_destroy       = true

  labels = local.common_labels

  depends_on = [
    module.iam
  ]
}
