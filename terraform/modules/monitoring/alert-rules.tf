# PrometheusRule for payment failure alerts
resource "kubernetes_manifest" "payment_failure_alert" {
  count = 1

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
      groups = [
        {
          name = "${var.app_name}.payment.rules"
          rules = [
            {
              alert = "PaymentFailures"
              expr  = "sum(increase(payment_failures_total[5m])) > 2"
              for   = "0m"
              labels = {
                severity = "critical"
                service  = var.app_name
              }
              annotations = {
                summary     = "Payment failures detected"
                description = "Payment service is experiencing failures. {{ $value }} payment failures in the last 5 minutes."
              }
            },
            {
              alert = "AzureBlobUploadFailures"
              expr  = "sum(increase(azure_blob_upload_failures_total[5m])) > 2"
              for   = "0m"
              labels = {
                severity = "critical"
                service  = var.app_name
              }
              annotations = {
                summary     = "Azure Blob Upload Payment Response Failures detected"
                description = "Azure Blob Upload Payment Response service is experiencing failures. {{ $value }} failures in the last 5 minutes."
              }
            },
            {
              alert = "GCSUploadFailures"
              expr  = "sum(increase(gcs_upload_failures_total[5m])) > 2"
              for   = "0m"
              labels = {
                severity = "critical"
                service  = var.app_name
              }
              annotations = {
                summary     = "GCS Payment Response Upload Failures detected"
                description = "GCS payment response upload is experiencing failures. {{ $value }} failures in the last 5 minutes."
              }
            }
          ]
        }
      ]
    }
  }

  depends_on = [helm_release.prometheus_stack]
}
