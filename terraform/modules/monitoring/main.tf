# Monitoring Module - Prometheus Stack
terraform {
  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.13"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.29"
    }
  }
}

# Create monitoring namespace
resource "kubernetes_namespace" "monitoring" {
  metadata {
    name = "monitoring"
    labels = merge(var.labels, {
      name = "monitoring"
    })
  }
}

# Deploy kube-prometheus-stack using Helm
resource "helm_release" "prometheus_stack" {
  name       = "prometheus-stack"
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  version    = "~> 57.0"
  namespace  = kubernetes_namespace.monitoring.metadata[0].name

  # Wait for deployment to complete
  wait          = true
  wait_for_jobs = true
  timeout       = 600

  values = [
    yamlencode({
      # Grafana configuration
      grafana = {
        enabled       = true
        adminPassword = var.grafana_admin_password
      }

      # Prometheus configuration
      prometheus = {
        prometheusSpec = {
          retention                               = var.prometheus_retention
          serviceMonitorSelectorNilUsesHelmValues = false
          podMonitorSelectorNilUsesHelmValues     = false
          storageSpec = {
            volumeClaimTemplate = {
              spec = {
                resources = {
                  requests = {
                    storage = var.prometheus_storage_size
                  }
                }
              }
            }
          }
          additionalScrapeConfigs = [
            {
              job_name = "${var.app_name}-app"
              kubernetes_sd_configs = [
                {
                  role = "endpoints"
                  namespaces = {
                    names = [var.app_namespace]
                  }
                }
              ]
              relabel_configs = [
                {
                  source_labels = ["__meta_kubernetes_service_name"]
                  action        = "keep"
                  regex         = "${var.app_service_name}"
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

      # AlertManager configuration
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
              {
                match = {
                  alertname = "PaymentFailures"
                }
                receiver = "pagerduty"
              },
              {
                match = {
                  alertname = "AzureBlobUploadFailures"
                }
                receiver = "pagerduty"
              },
              {
                match = {
                  alertname = "GCSUploadFailures"
                }
                receiver = "pagerduty"
              }
            ]
          }
          receivers = [
            {
              name = "default"
            },
            {
              name = "pagerduty"
              pagerduty_configs = [
                {
                  routing_key   = var.pagerduty_integration_key
                  description   = "{{ range .Alerts }}{{ .Annotations.summary }}{{ end }}"
                  client        = "Prometheus"
                  client_url    = "{{ .ExternalURL }}"
                  send_resolved = true
                }
              ]
            }
          ]
        }
      }
    })
  ]

  depends_on = [kubernetes_namespace.monitoring]
}

# ServiceMonitor will be created separately after Prometheus CRDs are installed
# This ensures the required Custom Resource Definitions are available
