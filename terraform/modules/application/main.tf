# Application Kubernetes Resources Module
terraform {
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 3.0"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.0"
    }
    external = {
      source  = "hashicorp/external"
      version = "~> 2.0"
    }
  }
}

variable "elasticsearch_egress_cidrs" {
  type        = list(string)
  description = "CIDRs allowed for outbound TCP to Elasticsearch when elasticsearch_env.enabled (use for DNS names; plain IPv4 in elasticsearch_env.host also gets /32 automatically)"
  default     = []
}

# Fixed pod egress HTTPS destinations (TCP/443). NetworkPolicy only understands
# CIDRs — it cannot name individual GCP API products. Cloud Storage, Pub/Sub,
# Bigtable, Spanner, KMS, Cloud SQL Admin, IAM, STS, and other client libraries
# that target *.googleapis.com share the same fronts when the VPC uses Private
# Google Access and Cloud DNS (or equivalent) sends googleapis names to
# restricted.googleapis.com VIPs below.
#
# Without that DNS path, public *.googleapis.com resolves to wider Google edges
# (see https://www.gstatic.com/ipranges/goog.json). Cloud SQL Auth Proxy, OAuth
# token (oauth2.googleapis.com), and GCS JSON API need TCP/443 to those fronts —
# var.googleapis_public_https_cidrs covers them (merged with restricted VIPs below).
#
# Sardine (api.sardine.ai): addresses captured at policy authoring time; re-check
# with dig if outbound TLS to Sardine fails after provider changes.
locals {
  payment_egress_https_cidrs = [
    "199.36.153.4/30",
    "199.36.153.8/30",
    "34.120.14.251/32",
    "2600:1901:0:6ccc::/128",
  ]

  payment_egress_https_dest_cidrs = distinct(concat(
    local.payment_egress_https_cidrs,
    var.googleapis_public_https_cidrs,
  ))

  # Elasticsearch: NetworkPolicy needs CIDRs. Plain IPv4 in host gets /32; hostnames
  # and URLs require var.elasticsearch_egress_cidrs (resolve DNS, use /32 or ranges).
  elasticsearch_host_for_policy   = try(split("/", replace(replace(var.elasticsearch_env.host, "https://", ""), "http://", ""))[0], "")
  elasticsearch_host_ip_candidate = split(":", local.elasticsearch_host_for_policy)[0]
  elasticsearch_host_ipv4_cidr = (
    var.elasticsearch_env.enabled &&
    local.elasticsearch_host_ip_candidate != "" &&
    can(cidrhost("${local.elasticsearch_host_ip_candidate}/32", 0))
  ) ? ["${local.elasticsearch_host_ip_candidate}/32"] : []
  elasticsearch_egress_dest_cidrs = distinct(concat(var.elasticsearch_egress_cidrs, local.elasticsearch_host_ipv4_cidr))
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
    CONTOSO_PAYMENT_URL      = var.contoso_payment_url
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
    SARDINE_BLOCK_THRESHOLD  = tostring(var.sardine_block_threshold)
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
# Default-deny egress for matched pods. Permitted: kube DNS, HTTPS to restricted
# Google API VIPs + public googleapis CIDRs (local.payment_egress_https_dest_cidrs), optional
# Elasticsearch (var.elasticsearch_env + elasticsearch_egress_cidrs / IPv4 host),
# Cloud SQL proxy to private IP:3307, GKE metadata for Workload Identity, and
# optional contoso-common on :80. Cloud SQL Auth Proxy outbound uses TCP 3307 to the
# instance private IP (Google tunnel port for all DB engines; see Cloud SQL docs).
#
# Note on GKE metadata server: GKE's iptables DNAT rewrites 169.254.169.254:80
# to 169.254.169.252:988 (the gke-metadata-server --addr) before Calico's filter
# evaluates the packet. The rule must match the post-DNAT destination.
locals {
  egress_policy_manifest = {
    apiVersion = "networking.k8s.io/v1"
    kind       = "NetworkPolicy"
    metadata = {
      name      = "${var.app_name}-egress-policy"
      namespace = var.namespace
    }
    spec = {
      podSelector = { matchLabels = { app = var.app_name } }
      policyTypes = ["Egress"]
      egress = concat(
        [
          # Allow DNS resolution (kube-dns)
          { ports = [{ port = 53, protocol = "UDP" }, { port = 53, protocol = "TCP" }] },
          # HTTPS: restricted Google API VIPs + optional public googleapis edges (sqladmin, etc.)
          {
            to    = [for cidr in local.payment_egress_https_dest_cidrs : { ipBlock = { cidr = cidr } }]
            ports = [{ port = 443, protocol = "TCP" }]
          },
          # Cloud SQL Auth Proxy tunnel port 3307 to instance private IP (RFC1918).
          # App→proxy is loopback (127.0.0.1:5432) and not filtered by NetworkPolicy.
          {
            to = [
              { ipBlock = { cidr = "10.0.0.0/8" } },
              { ipBlock = { cidr = "172.16.0.0/12" } },
              { ipBlock = { cidr = "192.168.0.0/16" } },
            ]
            ports = [{ port = 3307, protocol = "TCP" }, { port = 443, protocol = "TCP" }]
          },
          # GKE metadata server for Workload Identity token acquisition.
          # GKE iptables DNAT rewrites 169.254.169.254:80 → 169.254.169.252:988 before
          # Calico evaluates egress; rule must match the post-DNAT destination.
          {
            to    = [{ ipBlock = { cidr = "169.254.169.252/32" } }]
            ports = [{ port = 988, protocol = "TCP" }]
          },
        ],
        # Allow HTTP to contoso-common internal LB for feature flag queries (worker only).
        var.contoso_common_ip != "" ? [
          {
            to    = [{ ipBlock = { cidr = "${var.contoso_common_ip}/32" } }]
            ports = [{ port = 80, protocol = "TCP" }]
          }
        ] : [],
        # Allow HTTP to contoso-payment app pods for REST calls (worker only).
        # podSelector required: ClusterIP DNAT rewrites destination before NetworkPolicy
        # evaluation, making ipBlock rules ineffective for in-cluster service traffic.
        var.contoso_payment_app_label != "" ? [
          {
            to    = [{ podSelector = { matchLabels = { app = var.contoso_payment_app_label } } }]
            ports = [{ port = 8080, protocol = "TCP" }]
          }
        ] : [],
        # Elasticsearch (TLS) — same port as ELASTICSEARCH_* env (often 443).
        var.elasticsearch_env.enabled && length(local.elasticsearch_egress_dest_cidrs) > 0 ? [
          {
            to    = [for cidr in local.elasticsearch_egress_dest_cidrs : { ipBlock = { cidr = cidr } }]
            ports = [{ port = var.elasticsearch_env.port, protocol = "TCP" }]
          }
        ] : []
      )
    }
  }
}

# Applied via kubectl (local-exec) rather than kubernetes_manifest to avoid two issues:
# 1. Provider init at plan time fails for brand-new clusters (endpoint unknown until apply).
# 2. Field manager conflict when kubectl-patch previously owned .spec.egress.
#
# Drift detection: data.external checks actual policy existence at plan time.
# Returns "" when cluster/policy doesn't exist → trigger changes → null_resource re-runs.
data "external" "egress_policy_check" {
  count = var.enable_k8s ? 1 : 0
  program = ["bash", "-c", <<-EOF
    TMP_KC=$(mktemp)
    trap "rm -f $TMP_KC" EXIT
    which gke-gcloud-auth-plugin >/dev/null 2>&1 || gcloud components install gke-gcloud-auth-plugin --quiet || true
    KUBECONFIG="$TMP_KC" gcloud container clusters get-credentials "${var.cluster_name}" \
      --zone "${var.zone}" --project "${var.project_id}" --quiet 2>/dev/null || true
    EXISTS=$(KUBECONFIG="$TMP_KC" kubectl get networkpolicy "${var.app_name}-egress-policy" \
      -n "${var.namespace}" >/dev/null 2>&1 && echo "true" || echo "false")
    echo "{\"exists\": \"$EXISTS\"}"
  EOF
  ]
}

resource "null_resource" "payment_egress_policy" {
  count = var.enable_k8s ? 1 : 0

  triggers = {
    manifest_hash = sha256(jsonencode(local.egress_policy_manifest))
    cluster_name  = var.cluster_name
    zone          = var.zone
    project_id    = var.project_id
    app_name      = var.app_name
    namespace     = var.namespace
    policy_exists = data.external.egress_policy_check[count.index].result.exists
  }

  provisioner "local-exec" {
    command = <<-EOF
      which gke-gcloud-auth-plugin >/dev/null 2>&1 || gcloud components install gke-gcloud-auth-plugin --quiet || true
      gcloud container clusters get-credentials "${var.cluster_name}" \
        --zone "${var.zone}" --project "${var.project_id}" --quiet || exit 1
      printf '%s' '${base64encode(jsonencode(local.egress_policy_manifest))}' \
        | base64 -d | kubectl apply -f -
    EOF
  }

  provisioner "local-exec" {
    when    = destroy
    command = <<-EOF
      which gke-gcloud-auth-plugin >/dev/null 2>&1 || gcloud components install gke-gcloud-auth-plugin --quiet || true
      gcloud container clusters get-credentials "${self.triggers.cluster_name}" \
        --zone "${self.triggers.zone}" --project "${self.triggers.project_id}" --quiet || exit 0
      kubectl delete networkpolicy "${self.triggers.app_name}-egress-policy" \
        -n "${self.triggers.namespace}" --ignore-not-found
    EOF
  }

  depends_on = [kubernetes_deployment.app]
}

# Nightly payment reconciliation CronJob (Postgres vs Spanner consistency check).
# Only created for the web deployment to avoid duplicate CronJobs from worker module.
resource "kubernetes_cron_job_v1" "reconciliation" {
  count = var.enable_k8s && var.app_mode == "web" ? 1 : 0
  metadata {
    name      = "${var.app_name}-reconcile"
    namespace = var.namespace
    labels    = merge(var.labels, { app = "${var.app_name}-reconcile" })
  }
  spec {
    schedule                      = "0 2 * * *"
    timezone                      = "Etc/UTC"
    concurrency_policy            = "Forbid"
    successful_jobs_history_limit = 3
    failed_jobs_history_limit     = 3
    job_template {
      metadata {
        labels = merge(var.labels, { app = "${var.app_name}-reconcile" })
      }
      spec {
        backoff_limit = 2
        template {
          metadata {
            labels = merge(var.labels, { app = "${var.app_name}-reconcile" })
          }
          spec {
            service_account_name = var.service_account_name
            restart_policy       = "OnFailure"
            init_container {
              name           = "cloud-sql-proxy"
              restart_policy = "Always"
              image          = "gcr.io/cloud-sql-connectors/cloud-sql-proxy:2.8.0"
              args           = ["--private-ip=true", "--structured-logs", "--port=5432", var.db_env.connection_name]
              security_context {
                run_as_non_root = true
                run_as_user     = 65532
              }
              resources {
                limits   = { cpu = "100m", memory = "64Mi" }
                requests = { cpu = "25m", memory = "32Mi" }
              }
            }
            container {
              name              = "reconcile"
              image             = var.app_image
              image_pull_policy = "Always"
              args              = ["--app-mode=reconcile"]
              env_from {
                config_map_ref { name = kubernetes_config_map.app_env[0].metadata[0].name }
              }
              env_from {
                secret_ref { name = kubernetes_secret.app_secrets[0].metadata[0].name }
              }
              env {
                name = "POD_NAMESPACE"
                value_from {
                  field_ref {
                    field_path = "metadata.namespace"
                  }
                }
              }
              env {
                name  = "GOOGLE_APPLICATION_CREDENTIALS"
                value = "/var/secrets/google/key.json"
              }
              resources {
                limits   = { cpu = "200m", memory = "256Mi" }
                requests = { cpu = "50m", memory = "96Mi" }
              }
              volume_mount {
                name       = "google-key"
                mount_path = "/var/secrets/google"
                read_only  = true
              }
            }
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
    }
  }

  depends_on = [
    kubernetes_config_map.app_env,
    kubernetes_secret.app_secrets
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

