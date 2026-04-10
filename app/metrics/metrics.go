package metrics

import (
	"github.com/prometheus/client_golang/prometheus"
)

var (
	// HTTPRequestsSuccess HTTP request metrics - successful requests only
	HTTPRequestsSuccess = prometheus.NewCounter(prometheus.CounterOpts{
		Name: "http_requests_success_total",
		Help: "Total number of successful HTTP requests (200 OK)",
	})

	// PaymentFailures Payment failure metrics - critical for alerting
	PaymentFailures = prometheus.NewCounter(prometheus.CounterOpts{
		Name: "payment_failures_total",
		Help: "Total number of failed payments (for alerting when > 2)",
	})

	// Azure Blob Storage Payment Response Upload Failures
	AzureBlobUploadFailures = prometheus.NewCounter(prometheus.CounterOpts{
		Name: "azure_blob_upload_failures_total",
		Help: "Total number of failed payment response uploads to Azure Blob Storage (for alerting when > 2)",
	})

	// GCS Payment Response Upload Failures
	GCSUploadFailures = prometheus.NewCounter(prometheus.CounterOpts{
		Name: "gcs_upload_failures_total",
		Help: "Total number of failed payment response uploads to GCS (for alerting when > 2)",
	})
)

// Init initializes and registers all metrics
func Init() {
	prometheus.MustRegister(
		HTTPRequestsSuccess,
		PaymentFailures,
		AzureBlobUploadFailures,
		GCSUploadFailures,
	)
}

// RecordPaymentFailure records payment failure for alerting
func RecordPaymentFailure() {
	PaymentFailures.Inc()
}

// RecordSuccessfulRequest records successful HTTP requests
func RecordSuccessfulRequest() {
	HTTPRequestsSuccess.Inc()
}

// RecordAzureBlobUploadFailure records Azure Blob Storage payment response upload failure
func RecordAzureBlobUploadFailure() {
	AzureBlobUploadFailures.Inc()
}

// RecordGCSUploadFailure records GCS payment response upload failure
func RecordGCSUploadFailure() {
	GCSUploadFailures.Inc()
}
