# ServiceMonitor to scrape application metrics
resource "kubernetes_manifest" "app_service_monitor" {
  count = 1

  manifest = {
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "ServiceMonitor"

    metadata = {
      name      = "${var.app_name}-metrics"
      namespace = "monitoring"
      labels = merge(var.labels, {
        app = var.app_name
      })
    }

    spec = {
      selector = {
        matchLabels = {
          app = var.app_service_name
        }
      }

      namespaceSelector = {
        matchNames = [var.app_namespace]
      }

      endpoints = [
        {
          port     = "http"
          path     = "/metrics"
          interval = "30s"
        }
      ]
    }
  }

  depends_on = [helm_release.prometheus_stack]
}
