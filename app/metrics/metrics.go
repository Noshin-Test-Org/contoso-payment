package metrics

import (
	"github.com/prometheus/client_golang/prometheus"
)

var (
	// Database connectivity
	DBUp = prometheus.NewGauge(prometheus.GaugeOpts{
		Name: "db_up",
		Help: "Database connectivity status: 1 up, 0 down",
	})

	// Payment metrics
	PaymentsByStatus = prometheus.NewCounterVec(prometheus.CounterOpts{
		Name: "payments_total",
		Help: "Total number of payments by status",
	}, []string{"status"})

	// HTTP request metrics
	HTTPRequestsSuccess = prometheus.NewCounter(prometheus.CounterOpts{
		Name: "http_requests_success_total",
		Help: "Total number of successful HTTP requests (200 OK)",
	})

	HTTPRequestsFailure = prometheus.NewCounter(prometheus.CounterOpts{
		Name: "http_requests_failure_total",
		Help: "Total number of failed HTTP requests (non-200)",
	})
)

// Init initializes and registers all metrics
func Init() {
	prometheus.MustRegister(
		DBUp,
		PaymentsByStatus,
		HTTPRequestsSuccess,
		HTTPRequestsFailure,
	)
}

// RecordPayment records payment metrics
func RecordPayment(status string) {
	PaymentsByStatus.WithLabelValues(status).Inc()
}

// RecordHTTPRequest records HTTP request metrics
func RecordHTTPRequest(statusCode int) {
	if statusCode == 200 {
		HTTPRequestsSuccess.Inc()
	} else {
		HTTPRequestsFailure.Inc()
	}
}
