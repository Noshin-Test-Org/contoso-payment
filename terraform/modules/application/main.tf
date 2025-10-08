# Application Kubernetes Resources Module
terraform {
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.29"
    }
  }
}

# Namespace
resource "kubernetes_namespace" "app" {
  count = var.enable_k8s ? 1 : 0
  metadata { 
    name = var.namespace
    labels = var.labels
  }
}

# ConfigMap for application environment variables
resource "kubernetes_config_map" "app_env" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name      = "app-config"
    namespace = var.namespace
    labels    = var.labels
  }
  data = {
    SERVICE_NAME = var.service_name
  }
}

# Application deployment with exact current configuration
resource "kubernetes_deployment" "app" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name      = var.app_name
    namespace = var.namespace
    labels = merge(var.labels, {
      app = var.app_name
    })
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
        service_account_name = var.service_account_name

        container {
          name              = "app"
          image             = var.app_image
          image_pull_policy = "IfNotPresent"
          
          port {
            name           = "http"
            container_port = 8080
          }

          # Environment variables from ConfigMap
          env_from {
            config_map_ref {
              name = kubernetes_config_map.app_env[0].metadata[0].name
            }
          }
          
          # Pod field references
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

          # Database environment variables (matching current k8s_app.tf)
          env {
            name  = "DB_HOST"
            value = var.db_env.host
          }
          env {
            name  = "DB_PORT"
            value = var.db_env.port
          }
          env {
            name  = "DB_USER"
            value = var.db_env.user
          }
          env {
            name  = "DB_PASSWORD"
            value = var.db_env.password
          }
          env {
            name  = "DB_NAME"
            value = var.db_env.database
          }
          env {
            name  = "DB_SSLMODE"
            value = var.db_env.sslmode
          }
          env {
            name  = "CLOUD_SQL_CONNECTION"
            value = var.db_env.connection_name
          }
          
          # GCS environment variables
          env {
            name  = "GCS_BUCKET_NAME"
            value = var.gcs_env.bucket_name
          }
          env {
            name  = "GCS_BUCKET_LOCATION"
            value = var.gcs_env.bucket_location
          }
          env {
            name  = "GCS_PROJECT_ID"
            value = var.gcs_env.project_id
          }

          # Health checks (matching current configuration)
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
          
          # Resource limits (matching current configuration)
          resources {
            limits   = { cpu = "200m", memory = "256Mi" }
            requests = { cpu = "50m", memory = "96Mi" }
          }
        }

        # Cloud SQL Auth Proxy sidecar (matching current configuration)
        container {
          name  = "cloud-sql-proxy"
          image = "gcr.io/cloud-sql-connectors/cloud-sql-proxy:2.8.0"
          args = [
            "--private-ip=false",
            "--structured-logs",
            "--port=5432",
            var.db_env.connection_name,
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

# Service
resource "kubernetes_service" "app" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name      = var.app_name
    namespace = var.namespace
    labels = merge(var.labels, {
      app = var.app_name
    })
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
