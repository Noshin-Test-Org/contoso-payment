resource "kubernetes_namespace_v1" "test" {
  metadata {
    name = var.namespace_name
  }
}

resource "kubernetes_resource_quota_v1" "test_quota" {
  metadata {
    name      = var.quota_name
    namespace = kubernetes_namespace_v1.test.metadata[0].name
  }

  spec {
    hard = {
      "pods"            = var.quota_pods
      "requests.cpu"    = var.quota_requests_cpu
      "requests.memory" = var.quota_requests_memory
      "limits.cpu"      = var.quota_limits_cpu
      "limits.memory"   = var.quota_limits_memory
    }
  }
}
