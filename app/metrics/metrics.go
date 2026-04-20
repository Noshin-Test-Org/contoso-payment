package metrics

import (
	"database/sql"
	"time"

	"github.com/prometheus/client_golang/prometheus"
)

var (
	// HTTPRequestsSuccess HTTP request metrics - successful requests only
	HTTPRequestsSuccess = prometheus.NewCounter(prometheus.CounterOpts{
		Name: "http_requests_success_total",
		Help: "Total number of successful HTTP requests (200 OK)",
	})

	// HTTPRequestsFailure HTTP request metrics - non-2xx responses, labeled by path
	HTTPRequestsFailure = prometheus.NewCounterVec(prometheus.CounterOpts{
		Name: "http_requests_failure_total",
		Help: "Total number of failed HTTP requests (non-2xx status codes), labeled by path",
	}, []string{"path"})

	// HTTPRequestDuration latency histogram labeled by method and path
	HTTPRequestDuration = prometheus.NewHistogramVec(prometheus.HistogramOpts{
		Name:    "http_request_duration_seconds",
		Help:    "HTTP request latency in seconds, labeled by method and path",
		Buckets: prometheus.DefBuckets,
	}, []string{"method", "path"})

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
		HTTPRequestsFailure,
		HTTPRequestDuration,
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

// RecordFailedRequest records failed HTTP requests (non-2xx) labeled by path
func RecordFailedRequest(path string) {
	HTTPRequestsFailure.WithLabelValues(path).Inc()
}

// RecordRequestDuration records the latency of an HTTP request
func RecordRequestDuration(method, path string, duration time.Duration) {
	HTTPRequestDuration.WithLabelValues(method, path).Observe(duration.Seconds())
}

// RecordAzureBlobUploadFailure records Azure Blob Storage payment response upload failure
func RecordAzureBlobUploadFailure() {
	AzureBlobUploadFailures.Inc()
}

// RecordGCSUploadFailure records GCS payment response upload failure
func RecordGCSUploadFailure() {
	GCSUploadFailures.Inc()
}

// InitDBMetrics registers DB connection pool gauges that are evaluated on every Prometheus scrape
func InitDBMetrics(db *sql.DB) {
	prometheus.MustRegister(prometheus.NewGaugeFunc(prometheus.GaugeOpts{
		Name: "db_connections_open",
		Help: "Number of open connections to the database (in-use + idle)",
	}, func() float64 { return float64(db.Stats().OpenConnections) }))

	prometheus.MustRegister(prometheus.NewGaugeFunc(prometheus.GaugeOpts{
		Name: "db_connections_in_use",
		Help: "Number of database connections currently executing a query",
	}, func() float64 { return float64(db.Stats().InUse) }))

	prometheus.MustRegister(prometheus.NewGaugeFunc(prometheus.GaugeOpts{
		Name: "db_connections_idle",
		Help: "Number of idle database connections in the pool",
	}, func() float64 { return float64(db.Stats().Idle) }))

	prometheus.MustRegister(prometheus.NewGaugeFunc(prometheus.GaugeOpts{
		Name: "db_connections_wait_total",
		Help: "Total number of times a request waited for a connection from the pool",
	}, func() float64 { return float64(db.Stats().WaitCount) }))

	prometheus.MustRegister(prometheus.NewGaugeFunc(prometheus.GaugeOpts{
		Name: "db_pool_saturation",
		Help: "Ratio of in-use connections to open connections (0-1). Near 1 means pool is exhausted.",
	}, func() float64 {
		s := db.Stats()
		if s.OpenConnections == 0 {
			return 0
		}
		return float64(s.InUse) / float64(s.OpenConnections)
	}))
}
