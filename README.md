# RCA E2E Infrastructure

## Usage

### Prerequisites
- Terraform >= 1.14.9
- gcloud CLI configured

### Deploy
```bash
# 1. Configure terraform
cd terraform/environments/staging

# Update the config variables with staging values
cp terraform.tfvars.example terraform.tfvars

# 2. Deploy
terraform init -upgrade
terraform apply
```

### Force deployment after new image is published

This restarts pods and pulls the latest image:
```bash
kubectl rollout restart deployment/contoso-payment-staging-app -n contoso-payment
```

Check the rollout status:
```bash
kubectl rollout status deployment/contoso-payment-staging-app -n contoso-payment
```

Get current deployment info
```bash
kubectl get deployment contoso-payment-staging-app -n contoso-payment
```

### Access Application
```bash
# Get cluster credentials
gcloud container clusters get-credentials contoso-payment-staging-cluster --zone=us-central1-a

# Check status
kubectl get pods -n contoso-payment

# Port forward to application
kubectl port-forward -n contoso-payment svc/contoso-payment-staging-app 8080:80
```

### Access Monitoring UIs
```bash
# Grafana Dashboard (admin/prom-operator)
kubectl port-forward -n monitoring svc/prometheus-stack-grafana 3000:80

# Prometheus Metrics & Targets
kubectl port-forward -n monitoring svc/prometheus-stack-kube-prom-prometheus 9090:9090

# AlertManager
kubectl port-forward -n monitoring svc/prometheus-stack-kube-prom-alertmanager 9093:9093
```

## Configuration Variables

Check the `terraform.tfvars.example` file.

## Adding New Metrics and Alerts

This guide shows how to add a new metric and create a corresponding alert. We'll use the existing `PaymentFailure` metric as an example and demonstrate how to create a new `AzureBlobStorageFailure` metric and alert.

### Step 1: Define the Metric

Add the metric definition in `app/metrics/metrics.go`:

```go
var (
    // ... existing metrics ...

    // AzureBlobStorageFailures Azure Blob Storage failure metrics - critical for alerting
    AzureBlobStorageFailures = prometheus.NewCounter(prometheus.CounterOpts{
        Name: "azure_blob_storage_failures_total",
        Help: "Total number of failed Azure Blob Storage operations (for alerting when > 2)",
    })
)

// Init initializes and registers all metrics
func Init() {
    prometheus.MustRegister(
        HTTPRequestsSuccess,
        PaymentFailures,
        AzureBlobStorageFailures,  // Register the new metric
    )
}

// RecordAzureBlobStorageFailure records Azure Blob Storage failure for alerting
func RecordAzureBlobStorageFailure() {
    AzureBlobStorageFailures.Inc()
}
```

**Example from existing code (`app/metrics/metrics.go`):**
```go
// PaymentFailures Payment failure metrics - critical for alerting
PaymentFailures = prometheus.NewCounter(prometheus.CounterOpts{
    Name: "payment_failures_total",
    Help: "Total number of failed payments (for alerting when > 2)",
})
```

### Step 2: Use the Metric in Your Service Code

Record the metric when failures occur in your service code:

```go
import "github.com/xfabric-sec/terraform-contoso-payment/app/metrics"

// In your service method where Azure Blob Storage operations fail
if err != nil {
    metrics.RecordAzureBlobStorageFailure()
    // ... handle error ...
}
```

**Example from existing code (`app/service/payment.go`):**
```go
// Record payment failure metrics even when DB is down
metrics.RecordPaymentFailure()
```

### Step 3: Create the Prometheus Alert Rule

Add a new alert rule in `terraform/modules/monitoring/alert-rules.tf`. You can either:
- Add to the existing `kubernetes_manifest` resource, or
- Create a new `kubernetes_manifest` resource

**Option A: Add to existing resource (recommended for related alerts):**

```terraform
resource "kubernetes_manifest" "payment_failure_alert" {
  # ... existing configuration ...

  manifest = {
    # ... existing metadata ...
    
    spec = {
      groups = [
        {
          name = "${var.app_name}.payment.rules"
          rules = [
            # ... existing PaymentFailures alert ...
            {
              alert = "AzureBlobStorageFailures"
              expr  = "sum(increase(azure_blob_storage_failures_total[5m])) > 2"
              for   = "0m"
              labels = {
                severity = "critical"
                service  = var.app_name
              }
              annotations = {
                summary     = "Azure Blob Storage failures detected"
                description = "Azure Blob Storage service is experiencing failures. {{ $value }} failures in the last 5 minutes."
              }
            }
          ]
        }
      ]
    }
  }
}
```

**Option B: Create a new resource (recommended for different alert groups):**

```terraform
resource "kubernetes_manifest" "azure_blob_storage_failure_alert" {
  count = 1

  manifest = {
    apiVersion = "monitoring.coreos.com/v1"
    kind       = "PrometheusRule"

    metadata = {
      name      = "${var.app_name}-azure-blob-storage-alerts"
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
          name = "${var.app_name}.azure_blob_storage.rules"
          rules = [
            {
              alert = "AzureBlobStorageFailures"
              expr  = "sum(increase(azure_blob_storage_failures_total[5m])) > 2"
              for   = "0m"
              labels = {
                severity = "critical"
                service  = var.app_name
              }
              annotations = {
                summary     = "Azure Blob Storage failures detected"
                description = "Azure Blob Storage service is experiencing failures. {{ $value }} failures in the last 5 minutes."
              }
            }
          ]
        }
      ]
    }
  }

  depends_on = [helm_release.prometheus_stack]
}
```

**Example from existing code (`terraform/modules/monitoring/alert-rules.tf`):**
```terraform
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
}
```

### Step 4: Configure AlertManager Routing (Optional)

If you want the alert to be routed to a specific receiver (e.g., PagerDuty), add routing configuration in `terraform/modules/monitoring/main.tf`:

```terraform
route = {
  # ... existing configuration ...
  routes = [
    {
      match = {
        alertname = "PaymentFailures"
      }
      receiver = "pagerduty"
    },
    {
      match = {
        alertname = "AzureBlobStorageFailures"
      }
      receiver = "pagerduty"
    }
  ]
}
```

**Example from existing code (`terraform/modules/monitoring/main.tf`):**
```terraform
routes = [
  {
    match = {
      alertname = "PaymentFailures"
    }
    receiver = "pagerduty"
  }
]
```

### Step 5: Deploy the Changes

1. **Build and push the new Docker image:**
   ```bash
   ./build.sh
   ```

2. **Apply Terraform changes:**
   ```bash
   cd terraform/environments/staging
   terraform apply
   ```

3. **Force deployment to pull the new image:**
   ```bash
   kubectl rollout restart deployment/contoso-payment-staging-app -n contoso-payment
   ```

### Step 6: Verify the Metric and Alert

1. **Check if the metric is being exposed:**
   ```bash
   kubectl port-forward -n contoso-payment svc/contoso-payment-staging-app 8080:80
   curl http://localhost:8080/metrics | grep azure_blob_storage_failures_total
   ```

2. **Check Prometheus for the alert rule:**
   ```bash
   kubectl port-forward -n monitoring svc/prometheus-stack-kube-prom-prometheus 9090:9090
   # Open http://localhost:9090/rules and verify the alert rule appears
   ```

3. **Check AlertManager for active alerts:**
   ```bash
   kubectl port-forward -n monitoring svc/prometheus-stack-kube-prom-alertmanager 9093:9093
   # Open http://localhost:9093/#/alerts to see active alerts
   ```

### Alert Expression Explanation

The alert expression `sum(increase(azure_blob_storage_failures_total[5m])) > 2` means:
- `azure_blob_storage_failures_total` - The counter metric name
- `increase(...[5m])` - Calculate the increase in the counter over the last 5 minutes
- `sum(...)` - Sum across all instances/pods (if multiple replicas)
- `> 2` - Trigger alert if more than 2 failures occurred in the 5-minute window

You can adjust:
- **Time window**: Change `[5m]` to `[10m]`, `[1h]`, etc.
- **Threshold**: Change `> 2` to `> 5`, `> 10`, etc.
- **For duration**: Change `for = "0m"` to `for = "5m"` to require the condition to be true for 5 minutes before alerting

### Cleanup
```bash
terraform destroy
```
## CI Note

This repo includes Codex and Claude PR review workflows.
