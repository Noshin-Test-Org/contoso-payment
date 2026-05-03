# AWS Application Module — K8s deployment, service, configmap, secrets.
# No Cloud SQL Auth Proxy sidecar, no GCP credentials, no reconciliation CronJob.

resource "kubernetes_config_map" "app_env" {
  metadata {
    name      = "${var.app_name}-config"
    namespace = var.namespace
    labels    = var.labels
  }

  data = {
    SERVICE_NAME = var.service_name
    DB_HOST      = var.db_host
    DB_PORT      = var.db_port
    DB_USER      = var.db_user
    DB_NAME      = var.db_name
    DB_SSLMODE   = var.db_sslmode
    DB_POOL_SIZE = tostring(var.db_pool_size)

    # Elasticsearch — already on AWS, works as-is
    ELASTICSEARCH_HOST    = var.elasticsearch_host
    ELASTICSEARCH_PORT    = tostring(var.elasticsearch_port)
    ELASTICSEARCH_INDEX   = var.elasticsearch_index
    ELASTICSEARCH_ENABLED = tostring(var.elasticsearch_enabled)

    # GCP services — left empty, app nil-checks skip them
    GCS_BUCKET_NAME          = ""
    GCS_BUCKET_LOCATION      = ""
    GCS_PROJECT_ID           = ""
    COMMON_GCS_BUCKET_NAME   = ""
    PUBSUB_TOPIC_NAME        = ""
    PUBSUB_SUBSCRIPTION_NAME = ""
    PUBSUB_PROJECT_ID        = ""
    BIGTABLE_INSTANCE_NAME   = ""
    BIGTABLE_TABLE_NAME      = ""
    BIGTABLE_PROJECT_ID      = ""
    SPANNER_INSTANCE_NAME    = ""
    SPANNER_DATABASE_NAME    = ""
    SPANNER_PROJECT_ID       = ""
    KMS_PROJECT_ID           = ""
    KMS_LOCATION             = ""
    KMS_KEYRING_NAME         = ""
    KMS_CRYPTO_KEY_NAME      = ""
    CLOUD_SQL_CONNECTION     = ""

    NUM_WORKER_OBJECTS      = tostring(var.num_worker_objects)
    SARDINE_BLOCK_THRESHOLD = tostring(var.sardine_block_threshold)
    CONTOSO_COMMON_URL      = var.contoso_common_url
    CONTOSO_PAYMENT_URL     = var.contoso_payment_url
  }
}

resource "kubernetes_secret" "app_secrets" {
  metadata {
    name      = "${var.app_name}-secrets"
    namespace = var.namespace
    labels    = var.labels
  }

  data = {
    DB_PASSWORD            = var.db_password
    ELASTICSEARCH_USER     = var.elasticsearch_user
    ELASTICSEARCH_PASSWORD = var.elasticsearch_password
  }
}

resource "kubernetes_deployment" "app" {
  metadata {
    name      = var.app_name
    namespace = var.namespace
    labels    = merge(var.labels, { app = var.app_name })
  }

  spec {
    replicas = var.replicas

    selector {
      match_labels = { app = var.app_name }
    }

    template {
      metadata {
        labels = merge(var.labels, { app = var.app_name })
      }

      spec {
        service_account_name             = var.service_account_name
        termination_grace_period_seconds = 10

        # Single container — no Cloud SQL proxy sidecar needed on AWS
        container {
          name              = "app"
          image             = var.app_image
          image_pull_policy = "Always"
          args              = ["--app-mode=${var.app_mode}"]

          port {
            name           = "http"
            container_port = 8080
          }

          env_from {
            config_map_ref {
              name = kubernetes_config_map.app_env.metadata[0].name
            }
          }

          env_from {
            secret_ref {
              name = kubernetes_secret.app_secrets.metadata[0].name
            }
          }

          env {
            name = "POD_NAME"
            value_from {
              field_ref { field_path = "metadata.name" }
            }
          }

          env {
            name = "POD_NAMESPACE"
            value_from {
              field_ref { field_path = "metadata.namespace" }
            }
          }

          liveness_probe {
            http_get {
              path = "/healthz"
              port = "http"
            }
            initial_delay_seconds = 60
            period_seconds        = 30
          }

          readiness_probe {
            http_get {
              path = "/healthz"
              port = "http"
            }
            initial_delay_seconds = 60
            period_seconds        = 30
          }

          lifecycle {
            pre_stop {
              exec {
                command = ["sh", "-c", "sleep 2"]
              }
            }
          }

          resources {
            limits   = { cpu = "200m", memory = "256Mi" }
            requests = { cpu = "50m", memory = "96Mi" }
          }
        }
      }
    }
  }

  wait_for_rollout = false
}

resource "kubernetes_service" "app" {
  metadata {
    name      = var.app_name
    namespace = var.namespace
    labels    = merge(var.labels, { app = var.app_name })
  }

  spec {
    selector = { app = var.app_name }
    port {
      name        = "http"
      port        = 80
      target_port = "http"
    }
    type = "ClusterIP"
  }
}
