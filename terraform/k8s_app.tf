resource "kubernetes_config_map" "app_env" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name      = "app-config"
    namespace = var.k8s_namespace
  }
  data = {
    SERVICE_NAME = "rca-e2e-app"
  }
}

resource "kubernetes_deployment" "app" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name      = "rca-e2e-app"
    namespace = var.k8s_namespace
    labels = {
      app = "rca-e2e-app"
    }
  }
  spec {
    replicas = 1
    selector { match_labels = { app = "rca-e2e-app" } }
    template {
      metadata {
        labels = { app = "rca-e2e-app" }
      }
      spec {
        service_account_name = kubernetes_service_account.app_ksa[0].metadata[0].name

        container {
          name              = "app"
          image             = var.app_image
          image_pull_policy = "IfNotPresent"
          port {
            name           = "http"
            container_port = 8080
          }

          env_from {
            config_map_ref {
              name = kubernetes_config_map.app_env[0].metadata[0].name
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

          env {
            name = "DB_HOST"
            value_from {
              secret_key_ref {
                name = kubernetes_secret.db[0].metadata[0].name
                key  = "DB_HOST"
              }
            }
          }
          env {
            name = "DB_PORT"
            value_from {
              secret_key_ref {
                name = kubernetes_secret.db[0].metadata[0].name
                key  = "DB_PORT"
              }
            }
          }
          env {
            name = "DB_USER"
            value_from {
              secret_key_ref {
                name = kubernetes_secret.db[0].metadata[0].name
                key  = "DB_USER"
              }
            }
          }
          env {
            name = "DB_PASSWORD"
            value_from {
              secret_key_ref {
                name = kubernetes_secret.db[0].metadata[0].name
                key  = "DB_PASSWORD"
              }
            }
          }
          env {
            name = "DB_NAME"
            value_from {
              secret_key_ref {
                name = kubernetes_secret.db[0].metadata[0].name
                key  = "DB_NAME"
              }
            }
          }
          env {
            name = "DB_SSLMODE"
            value_from {
              secret_key_ref {
                name = kubernetes_secret.db[0].metadata[0].name
                key  = "DB_SSLMODE"
              }
            }
          }

          liveness_probe {
            http_get {
              path = "/healthz"
              port = "http"
            }
            initial_delay_seconds = 10
            period_seconds        = 20
          }
          readiness_probe {
            http_get {
              path = "/healthz"
              port = "http"
            }
            initial_delay_seconds = 5
            period_seconds        = 10
          }
          resources {
            limits   = { cpu = "200m", memory = "256Mi" }
            requests = { cpu = "50m", memory = "96Mi" }
          }
        }

        # Cloud SQL Auth Proxy sidecar
        container {
          name  = "cloud-sql-proxy"
          image = "gcr.io/cloud-sql-connectors/cloud-sql-proxy:2.8.0"
          args = [
            "--private-ip=false",
            "--structured-logs",
            "--port=5432",
            "--verbose",
            google_sql_database_instance.pg.connection_name,
          ]
          security_context {
            run_as_non_root = true
            run_as_user     = 65532
          }
          resources {
            limits   = { cpu = "100m", memory = "64Mi" }
            requests = { cpu = "25m", memory = "32Mi" }
          }
        }
      }
    }
  }
  wait_for_rollout = false
}

resource "kubernetes_service" "app" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name      = "rca-e2e-app"
    namespace = var.k8s_namespace
    labels = {
      app = "rca-e2e-app"
    }
  }
  spec {
    selector = { app = "rca-e2e-app" }
    port {
      name        = "http"
      port        = 80
      target_port = "http"
    }
    type = "ClusterIP"
  }
}
