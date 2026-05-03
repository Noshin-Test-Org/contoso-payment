# AWS Monitoring Module — identical kube-prometheus-stack as GCP deployment.

resource "kubernetes_namespace" "monitoring" {
  metadata {
    name   = "monitoring"
    labels = merge(var.labels, { name = "monitoring" })
  }
}

resource "helm_release" "prometheus_stack" {
  name       = "prometheus-stack"
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  version    = "~> 57.0"
  namespace  = kubernetes_namespace.monitoring.metadata[0].name

  wait          = true
  wait_for_jobs = true
  timeout       = 600

  values = [
    yamlencode({
      grafana = {
        enabled       = true
        adminPassword = var.grafana_admin_password
      }
      prometheus = {
        prometheusSpec = {
          retention                               = var.prometheus_retention
          serviceMonitorSelectorNilUsesHelmValues = false
          podMonitorSelectorNilUsesHelmValues     = false
          storageSpec = {
            volumeClaimTemplate = {
              spec = {
                resources = { requests = { storage = var.prometheus_storage_size } }
              }
            }
          }
          additionalScrapeConfigs = [
            {
              job_name = "${var.app_name}-app"
              kubernetes_sd_configs = [{
                role       = "endpoints"
                namespaces = { names = [var.app_namespace] }
              }]
              relabel_configs = [
                {
                  source_labels = ["__meta_kubernetes_service_name"]
                  action        = "keep"
                  regex         = var.app_service_name
                },
                {
                  source_labels = ["__meta_kubernetes_endpoint_port_name"]
                  action        = "keep"
                  regex         = "http"
                }
              ]
            }
          ]
        }
      }
      alertmanager = {
        enabled = true
        config = {
          global = {
            pagerduty_url = var.pagerduty_integration_key != "" ? "https://events.pagerduty.com/v2/enqueue" : null
          }
          route = {
            group_by        = ["alertname"]
            group_wait      = "10s"
            group_interval  = "10s"
            repeat_interval = "1h"
            receiver        = "default"
            routes = [
              { match = { alertname = "PaymentFailures" }, receiver = "pagerduty" },
              { match = { alertname = "AzureBlobUploadFailures" }, receiver = "pagerduty" },
              { match = { alertname = "GCSUploadFailures" }, receiver = "pagerduty" },
            ]
          }
          receivers = [
            { name = "default" },
            {
              name = "pagerduty"
              pagerduty_configs = [{
                routing_key   = var.pagerduty_integration_key
                description   = "{{ range .Alerts }}{{ .Annotations.summary }}{{ end }}"
                client        = "Prometheus"
                client_url    = "{{ .ExternalURL }}"
                send_resolved = true
              }]
            }
          ]
        }
      }
    })
  ]

  depends_on = [kubernetes_namespace.monitoring]
}

# Alert rules — identical to GCP deployment
resource "kubernetes_manifest" "payment_failure_alert" {
  manifest = {
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "PrometheusRule"
    metadata = {
      name      = "${var.app_name}-payment-alerts"
      namespace = "monitoring"
      labels = merge(var.labels, {
        app        = var.app_name
        prometheus = "kube-prometheus"
        role       = "alert-rules"
        release    = "prometheus-stack"
      })
    }
    spec = {
      groups = [{
        name = "${var.app_name}.payment.rules"
        rules = [
          {
            alert = "PaymentFailures"
            expr  = "sum(increase(payment_failures_total[5m])) > 2"
            for   = "0m"
            labels      = { severity = "critical", service = var.app_name }
            annotations = { summary = "Payment failures detected", description = "Payment service is experiencing failures. {{ $value }} payment failures in the last 5 minutes." }
          },
          {
            alert = "AzureBlobUploadFailures"
            expr  = "sum(increase(azure_blob_upload_failures_total[5m])) > 2"
            for   = "0m"
            labels      = { severity = "critical", service = var.app_name }
            annotations = { summary = "Azure Blob Upload Failures detected", description = "Azure Blob Upload is experiencing failures. {{ $value }} failures in the last 5 minutes." }
          },
          {
            alert = "GCSUploadFailures"
            expr  = "sum(increase(gcs_upload_failures_total[5m])) > 2"
            for   = "0m"
            labels      = { severity = "critical", service = var.app_name }
            annotations = { summary = "GCS Upload Failures detected", description = "GCS upload is experiencing failures. {{ $value }} failures in the last 5 minutes." }
          },
        ]
      }]
    }
  }

  depends_on = [helm_release.prometheus_stack]
}
