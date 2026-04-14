# Application Kubernetes Resources Module
terraform {
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.29"
    }
  }
}

# Namespace is created by the IAM module

# ConfigMap for non-sensitive environment variables
resource "kubernetes_config_map" "app_env" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name      = "${var.app_name}-config"
    namespace = var.namespace
    labels    = var.labels
  }
  data = {
    SERVICE_NAME             = var.service_name
    CONTOSO_COMMON_URL       = var.contoso_common_url
    GCS_BUCKET_NAME          = var.gcs_env.bucket_name
    GCS_BUCKET_LOCATION      = var.gcs_env.bucket_location
    GCS_PROJECT_ID           = var.gcs_env.project_id
    COMMON_GCS_BUCKET_NAME   = var.common_gcs_env.bucket_name
    DB_HOST                  = var.db_env.host
    DB_PORT                  = var.db_env.port
    DB_USER                  = var.db_env.user
    DB_NAME                  = var.db_env.database
    DB_SSLMODE               = var.db_env.sslmode
    CLOUD_SQL_CONNECTION     = var.db_env.connection_name
    DB_POOL_SIZE             = tostring(var.db_env.pool_size)
    ELASTICSEARCH_HOST       = var.elasticsearch_env.host
    ELASTICSEARCH_PORT       = tostring(var.elasticsearch_env.port)
    ELASTICSEARCH_INDEX      = var.elasticsearch_env.index
    ELASTICSEARCH_ENABLED    = tostring(var.elasticsearch_env.enabled)
    PUBSUB_TOPIC_NAME        = var.pubsub_env.topic_name
    PUBSUB_SUBSCRIPTION_NAME = var.pubsub_env.subscription_name
    PUBSUB_PROJECT_ID        = var.pubsub_env.project_id
    BIGTABLE_INSTANCE_NAME   = var.bigtable_env.instance_name
    BIGTABLE_TABLE_NAME      = var.bigtable_env.table_name
    BIGTABLE_PROJECT_ID      = var.bigtable_env.project_id
    SPANNER_INSTANCE_NAME    = var.spanner_env.instance_name
    SPANNER_DATABASE_NAME    = var.spanner_env.database_name
    SPANNER_PROJECT_ID       = var.spanner_env.project_id
    KMS_PROJECT_ID           = var.kms_env.project_id
    KMS_LOCATION             = var.kms_env.location
    KMS_KEYRING_NAME         = var.kms_env.keyring_name
    KMS_CRYPTO_KEY_NAME      = var.kms_env.crypto_key_name
    NUM_WORKER_OBJECTS       = tostring(var.num_worker_objects)
  }
}

# Secret for sensitive environment variables
resource "kubernetes_secret" "app_secrets" {
  count = var.enable_k8s ? 1 : 0
  metadata {
    name      = "${var.app_name}-secrets"
    namespace = var.namespace
    labels    = var.labels
  }
  data = {
    DB_PASSWORD                    = var.db_env.password
    ELASTICSEARCH_USER             = var.elasticsearch_env.user
    ELASTICSEARCH_PASSWORD         = var.elasticsearch_env.password
    google-application-credentials = base64decode(var.service_account_key)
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
        service_account_name             = var.service_account_name
        termination_grace_period_seconds = 10 # Shorter grace period

        container {
          name              = "app"
          image             = var.app_image
          image_pull_policy = "Always"
          args              = ["--app-mode=${var.app_mode}"]

          port {
            name           = "http"
            container_port = 8080
          }

          # Non-sensitive environment variables from ConfigMap
          env_from {
            config_map_ref {
              name = kubernetes_config_map.app_env[0].metadata[0].name
            }
          }

          # Sensitive environment variables from Secret
          env_from {
            secret_ref {
              name = kubernetes_secret.app_secrets[0].metadata[0].name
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

          # Google Cloud configuration
          env {
            name  = "GOOGLE_APPLICATION_CREDENTIALS"
            value = "/var/secrets/google/key.json"
          }
          env {
            name  = "GCLOUD_PROJECT"
            value = var.pubsub_env.project_id
          }

          # Health checks (matching current configuration)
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

          # Lifecycle hooks for graceful shutdown
          lifecycle {
            pre_stop {
              exec {
                command = ["sh", "-c", "sleep 2"]
              }
            }
          }

          # Resource limits (matching current configuration)
          resources {
            limits   = { cpu = "200m", memory = "256Mi" }
            requests = { cpu = "50m", memory = "96Mi" }
          }

          # Volume mounts for service account
          volume_mount {
            name       = "google-key"
            mount_path = "/var/secrets/google"
            read_only  = true
          }
        }

        # Cloud SQL Auth Proxy sidecar — uses Workload Identity (ADC) for authentication.
        # No credentials file needed; the GKE metadata server provides tokens via WI.
        container {
          name  = "cloud-sql-proxy"
          image = "gcr.io/cloud-sql-connectors/cloud-sql-proxy:2.8.0"
          args = [
            "--private-ip=true",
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

        # Volumes
        volume {
          name = "google-key"
          secret {
            secret_name = kubernetes_secret.app_secrets[0].metadata[0].name
            items {
              key  = "google-application-credentials"
              path = "key.json"
            }
          }
        }
      }
    }
  }
  wait_for_rollout = false

  depends_on = [
    kubernetes_config_map.app_env,
    kubernetes_secret.app_secrets
  ]
}

# Payment service egress network policy
# Restricts outbound traffic from payment pods to approved destinations only.
# Default-deny egress — only DNS, outbound HTTPS, Cloud SQL, and the GKE
# node-local metadata server are permitted.
#
# Note on GCP API CIDRs: the restricted.googleapis.com ranges (199.36.153.4/30,
# 199.36.153.8/30) only work when the VPC DNS policy overrides googleapis.com
# resolution. Without that DNS configuration, GCP APIs resolve to regular Google
# public IPs. We allow all HTTPS outbound instead to avoid this dependency.
#
# Note on GKE metadata server: GKE's iptables DNAT rewrites 169.254.169.254:80
# to 169.254.169.252:988 (the gke-metadata-server --addr) before Calico's filter
# evaluates the packet. The rule must match the post-DNAT destination.
resource "kubernetes_manifest" "payment_egress_policy" {
  count = var.enable_k8s ? 1 : 0
  manifest = {
    apiVersion = "networking.k8s.io/v1"
    kind       = "NetworkPolicy"
    metadata = {
      name      = "${var.app_name}-egress-policy"
      namespace = var.namespace
    }
    spec = {
      podSelector = {
        matchLabels = {
          app = var.app_name
        }
      }
      policyTypes = ["Egress"]
      egress = concat(
        [
          # Allow DNS resolution (kube-dns)
          {
            ports = [
              { port = 53, protocol = "UDP" },
              { port = 53, protocol = "TCP" }
            ]
          },
          # Allow all outbound HTTPS — covers GCP APIs (Cloud Storage, Pub/Sub,
          # Bigtable, Spanner, KMS, Cloud SQL Admin, IAM, STS), Sardine fraud
          # detection (api.sardine.ai), and any other TLS-only service.
          {
            to    = [{ ipBlock = { cidr = "0.0.0.0/0" } }]
            ports = [{ port = 443, protocol = "TCP" }]
          },
          # Allow Cloud SQL Auth Proxy to reach the instance private IP.
          # The proxy sidecar uses --private-ip=true and connects to the Cloud SQL
          # instance on port 3307 over its VPC private address (10.x.x.x).
          # The app→proxy hop is loopback (127.0.0.1:5432) and is not subject to
          # NetworkPolicy — only this outbound proxy→SQL leg needs an explicit rule.
          {
            to    = [{ ipBlock = { cidr = "10.0.0.0/8" } }]
            ports = [{ port = 3307, protocol = "TCP" }]
          },
          # Allow GKE metadata server for Workload Identity token acquisition.
          # GKE's iptables DNAT rewrites 169.254.169.254:80 to 169.254.169.252:988
          # (gke-metadata-server --addr) before Calico evaluates egress. The rule
          # must match the post-DNAT destination, not the original link-local address.
          {
            to    = [{ ipBlock = { cidr = "169.254.169.252/32" } }]
            ports = [{ port = 988, protocol = "TCP" }]
          }
        ],
        # Allow HTTP to contoso-common internal LB for feature flag queries (worker only).
        var.contoso_common_ip != "" ? [
          {
            to    = [{ ipBlock = { cidr = "${var.contoso_common_ip}/32" } }]
            ports = [{ port = 80, protocol = "TCP" }]
          }
        ] : []
      )
    }
  }

  depends_on = [
    kubernetes_deployment.app
  ]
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

  depends_on = [
    kubernetes_deployment.app
  ]
}

