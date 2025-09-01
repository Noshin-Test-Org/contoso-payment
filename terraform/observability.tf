resource "helm_release" "kps" {
  count           = var.enable_k8s ? 1 : 0
  name             = "kube-prometheus-stack"
  repository       = "https://prometheus-community.github.io/helm-charts"
  chart            = "kube-prometheus-stack"
  version          = "58.5.0"
  namespace        = "monitoring"
  create_namespace = true
  wait             = true
  timeout          = 600
  wait_for_jobs    = true
  skip_crds        = false

  values = [
    <<-YAML
    defaultRules:
      create: true
    grafana:
      enabled: false
    alertmanager:
      enabled: true
    prometheus:
      prometheusSpec:
        podMonitorSelectorNilUsesHelmValues: false
        serviceMonitorSelectorNilUsesHelmValues: false
    YAML
  ]
}

resource "time_sleep" "wait_for_prom_crds" {
  count           = var.enable_k8s ? 1 : 0
  depends_on      = [helm_release.kps]
  create_duration = "120s"
}

resource "kubernetes_manifest" "app_service_monitor" {
  count    = var.enable_k8s ? 1 : 0
  manifest = {
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "ServiceMonitor"
    metadata = {
      name      = "rca-e2e-app"
      namespace = var.k8s_namespace
      labels = {
        release = helm_release.kps[0].name
      }
    }
    spec = {
      selector          = { matchLabels = { app = "rca-e2e-app" } }
      namespaceSelector = { matchNames = [var.k8s_namespace] }
      endpoints         = [{ port = "http", interval = "15s", path = "/metrics" }]
    }
  }
  depends_on = [time_sleep.wait_for_prom_crds]
}

# PrometheusRule with alerting rules
resource "kubernetes_manifest" "app_rules" {
  count    = var.enable_k8s ? 1 : 0
  manifest = {
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "PrometheusRule"
    metadata = {
      name      = "rca-e2e-rules"
      namespace = "monitoring"
      labels = {
        release = helm_release.kps[0].name
      }
    }
    spec = {
      groups = [
        {
          name = "rca-e2e"
          rules = [
            {
              alert  = "DatabaseDown"
              expr   = "db_up == 0"
              for    = "2m"
              labels = { severity = "critical" }
              annotations = {
                summary     = "Database connectivity down"
                description = "The application cannot reach the database (db_up == 0)."
              }
            },
            {
              alert  = "DatabaseConfigError"
              expr   = "increase(db_config_error_total[5m]) > 0"
              for    = "1m"
              labels = { severity = "warning" }
              annotations = {
                summary     = "Database configuration error"
                description = "The application reported a database configuration error."
              }
            }
          ]
        }
      ]
    }
  }
  depends_on = [time_sleep.wait_for_prom_crds]
}

resource "helm_release" "fluentbit" {
  count      = var.enable_k8s ? 1 : 0
  name       = "fluent-bit"
  repository = "https://fluent.github.io/helm-charts"
  chart      = "fluent-bit"
  version    = "0.46.10"
  namespace  = var.k8s_namespace

  values = [
    <<-YAML
    serviceAccount:
      create: true
    config:
      service: |
        [SERVICE]
            Parsers_File    parsers.conf
      inputs: |
        [INPUT]
            Name              tail
            Path              /var/log/containers/*.log
            Parser            docker
            Tag               kube.*
            Refresh_Interval  5
            Skip_Long_Lines   On
      filters: |
        [FILTER]
            Name                kubernetes
            Match               kube.*
            Kube_Tag_Prefix     kube.var.log.containers.
            Merge_Log           On
            Keep_Log            On
      outputs: |
        [OUTPUT]
            Name            es
            Match           *
            Host            ${replace(var.es_endpoint, "https://", "")}
            Port            ${var.es_port}
            HTTP_User       ${var.es_username}
            HTTP_Passwd     ${var.es_password}
            tls             On
            tls.verify      Off
            Logstash_Format On
            Logstash_Prefix rca-e2e
    parsers:
      enabled: true
      regex: |
        [PARSER]
            Name   docker
            Format json
            Time_Key time
            Time_Format %Y-%m-%dT%H:%M:%S.%L
    YAML
  ]
}
