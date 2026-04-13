# ── Namespace ─────────────────────────────────────────────────────────────────

resource "kubernetes_namespace" "uc10" {
  metadata {
    name = "uc10"
    labels = {
      app        = "uc10"
      managed-by = "terraform"
    }
  }
}

# ── Shared ConfigMap ──────────────────────────────────────────────────────────

resource "kubernetes_config_map" "uc10_config" {
  metadata {
    name      = "uc10-config"
    namespace = kubernetes_namespace.uc10.metadata[0].name
  }

  data = {
    DB_HOST      = var.db_host
    DB_PORT      = "5432"
    DB_USER      = var.db_user
    DB_NAME      = var.db_name
    DB_SSLMODE   = "disable"
    DB_POOL_SIZE = tostring(var.db_pool_size)
  }
}

# ── Shared Secret ─────────────────────────────────────────────────────────────

resource "kubernetes_secret" "uc10_secrets" {
  metadata {
    name      = "uc10-secrets"
    namespace = kubernetes_namespace.uc10.metadata[0].name
  }

  data = {
    DB_PASSWORD = var.db_password
  }
}

# ── API Service Deployment (3 replicas) ───────────────────────────────────────

resource "kubernetes_deployment" "uc10_api" {
  metadata {
    name      = "uc10-api"
    namespace = kubernetes_namespace.uc10.metadata[0].name
    labels    = { app = "uc10-api" }
  }

  spec {
    replicas = var.api_replicas

    selector {
      match_labels = { app = "uc10-api" }
    }

    template {
      metadata {
        labels = { app = "uc10-api" }
      }

      spec {
        container {
          name  = "app"
          image = var.app_image
          args  = ["--app-mode=web"]

          port {
            container_port = 8080
          }

          env {
            name  = "SERVICE_NAME"
            value = "uc10-api"
          }

          env_from {
            config_map_ref {
              name = kubernetes_config_map.uc10_config.metadata[0].name
            }
          }

          env_from {
            secret_ref {
              name = kubernetes_secret.uc10_secrets.metadata[0].name
            }
          }

          liveness_probe {
            http_get {
              path = "/healthz"
              port = 8080
            }
            initial_delay_seconds = 5
            period_seconds        = 10
          }

          readiness_probe {
            http_get {
              path = "/healthz"
              port = 8080
            }
            initial_delay_seconds = 3
            period_seconds        = 5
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

# ── Worker Service Deployment (2 replicas) ────────────────────────────────────

resource "kubernetes_deployment" "uc10_worker" {
  metadata {
    name      = "uc10-worker"
    namespace = kubernetes_namespace.uc10.metadata[0].name
    labels    = { app = "uc10-worker" }
  }

  spec {
    replicas = var.worker_replicas

    selector {
      match_labels = { app = "uc10-worker" }
    }

    template {
      metadata {
        labels = { app = "uc10-worker" }
      }

      spec {
        container {
          name  = "app"
          image = var.app_image
          args  = ["--app-mode=worker"]

          port {
            container_port = 8080
          }

          env {
            name  = "SERVICE_NAME"
            value = "uc10-worker"
          }

          env_from {
            config_map_ref {
              name = kubernetes_config_map.uc10_config.metadata[0].name
            }
          }

          env_from {
            secret_ref {
              name = kubernetes_secret.uc10_secrets.metadata[0].name
            }
          }

          liveness_probe {
            http_get {
              path = "/healthz"
              port = 8080
            }
            initial_delay_seconds = 5
            period_seconds        = 10
          }

          readiness_probe {
            http_get {
              path = "/healthz"
              port = 8080
            }
            initial_delay_seconds = 3
            period_seconds        = 5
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
