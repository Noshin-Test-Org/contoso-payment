package logging

import (
	"context"
	"contoso-payment/common"
	"crypto/tls"
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"strings"
	"sync/atomic"
	"time"

	"github.com/elastic/go-elasticsearch/v6"
	"github.com/google/uuid"
)

// LogEntry represents a structured log entry for Elasticsearch
type LogEntry struct {
	LogID      string         `json:"log_id"`
	Timestamp  string         `json:"@timestamp"`
	PodName    string         `json:"pod_name,omitempty"`
	Namespace  string         `json:"namespace,omitempty"`
	Service    string         `json:"service"`
	Severity   string         `json:"severity"`
	Message    string         `json:"message"`
	Error      string         `json:"error,omitempty"`
	Component  string         `json:"component,omitempty"`
	RemoteAddr string         `json:"remote_addr,omitempty"`
	Details    map[string]any `json:"details,omitempty"`
}

// ESConfig holds Elasticsearch configuration
type ESConfig struct {
	Host     string
	Port     string
	User     string
	Password string
	Index    string
	Enabled  bool
}

// Logger provides structured JSON logging for Elasticsearch
type Logger struct {
	serviceName       string
	podName           string
	namespace         string
	esClient          *elasticsearch.Client
	esConfig          ESConfig
	skipEsLog         atomic.Bool
	esLogFailureCount atomic.Int32
}

// NewLogger creates a new structured logger without Elasticsearch
func NewLogger(serviceName string) *Logger {
	return &Logger{
		serviceName: serviceName,
		podName:     os.Getenv("POD_NAME"),
		namespace:   os.Getenv("POD_NAMESPACE"),
		esConfig:    ESConfig{Enabled: false},
	}
}

// NewLoggerWithES creates a new structured logger with Elasticsearch support
func NewLoggerWithES(serviceName string, esConfig ESConfig) *Logger {
	logger := &Logger{
		serviceName: serviceName,
		podName:     os.Getenv("POD_NAME"),
		namespace:   os.Getenv("POD_NAMESPACE"),
		esConfig:    esConfig,
	}

	if esConfig.Enabled && esConfig.Host != "" {
		if client, err := createESClient(esConfig); err == nil {
			logger.esClient = client
		} else {
			fmt.Printf(`{"severity":"WARN","message":"Failed to initialize Elasticsearch client: %s","component":"logger"}%s`, err.Error(), "\n")
		}
	}

	return logger
}

// createESClient creates and configures an Elasticsearch client
func createESClient(config ESConfig) (*elasticsearch.Client, error) {
	// Build the URL
	protocol := "https"
	if config.Port == "80" {
		protocol = "http"
	}
	url := fmt.Sprintf("%s://%s:%s", protocol, config.Host, config.Port)

	cfg := elasticsearch.Config{
		Addresses: []string{url},
		Transport: &http.Transport{
			TLSClientConfig: &tls.Config{
				InsecureSkipVerify: true, // For AWS ES domains
			},
		},
	}

	// Add authentication if provided
	if config.User != "" && config.Password != "" {
		cfg.Username = config.User
		cfg.Password = config.Password
	}

	return elasticsearch.NewClient(cfg)
}

// Info logs an informational message
func (l *Logger) Info(component, message string, details map[string]any) {
	l.log("INFO", component, message, "", "", details)
}

// InfoWithAddr logs an informational message with remote address
func (l *Logger) InfoWithAddr(component, message, remoteAddr string, details map[string]any) {
	l.log("INFO", component, message, remoteAddr, "", details)
}

// Warn logs a warning message
func (l *Logger) Warn(component, message string, details map[string]any) {
	l.log("WARN", component, message, "", "", details)
}

// WarnWithAddr logs a warning message with remote address
func (l *Logger) WarnWithAddr(component, message, remoteAddr string, details map[string]any) {
	l.log("WARN", component, message, remoteAddr, "", details)
}

// WarnWithDetails logs a warning message with error details
func (l *Logger) WarnWithDetails(component, message, errorDetails string, details map[string]any) {
	l.log("WARN", component, message, "", errorDetails, details)
}

// WarnWithAddrAndDetails logs a warning message with remote address and error details
func (l *Logger) WarnWithAddrAndDetails(component, message, remoteAddr, errorDetails string, details map[string]any) {
	l.log("WARN", component, message, remoteAddr, errorDetails, details)
}

// Error logs an error message
func (l *Logger) Error(component, message string, details map[string]any) {
	l.log("ERROR", component, message, "", "", details)
}

// ErrorWithAddr logs an error message with remote address
func (l *Logger) ErrorWithAddr(component, message, remoteAddr string, details map[string]any) {
	l.log("ERROR", component, message, remoteAddr, "", details)
}

// ErrorWithDetails logs an error message with error details
func (l *Logger) ErrorWithDetails(component, message, errorDetails string, details map[string]any) {
	l.log("ERROR", component, message, "", errorDetails, details)
}

// ErrorWithAddrAndDetails logs an error message with remote address and error details
func (l *Logger) ErrorWithAddrAndDetails(component, message, remoteAddr, errorDetails string, details map[string]any) {
	l.log("ERROR", component, message, remoteAddr, errorDetails, details)
}

// Fatal logs a fatal message and exits
func (l *Logger) Fatal(component, message string, details map[string]any) {
	l.log("FATAL", component, message, "", "", details)
	os.Exit(1)
}

// FatalWithDetails logs a fatal message with error details and exits
func (l *Logger) FatalWithDetails(component, message, errorDetails string, details map[string]any) {
	l.log("FATAL", component, message, "", errorDetails, details)
	os.Exit(1)
}

// log is the internal logging method
func (l *Logger) log(severity, component, message, remoteAddr, errorDetails string, details map[string]any) {
	entry := LogEntry{
		LogID:      uuid.New().String(),
		Timestamp:  time.Now().UTC().Format("2006-01-02T15:04:05.000Z"),
		PodName:    l.podName,
		Namespace:  l.namespace,
		Service:    l.serviceName,
		Severity:   severity,
		Message:    message,
		Error:      errorDetails,
		Component:  component,
		RemoteAddr: remoteAddr,
		Details:    details,
	}

	jsonData, err := json.Marshal(entry)
	if err != nil {
		// Fallback to simple log if JSON marshaling fails
		fmt.Printf(`{"severity":"%s","message":"JSON marshal error: %s","error":"%s"}%s`, "ERROR", err.Error(), entry.Message, "\n")
		return
	}

	// Always output to stdout (for existing functionality and container logs)
	fmt.Println(string(jsonData))

	// Also send to Elasticsearch if client is available and not disabled due to failures
	if l.esClient != nil && l.esConfig.Enabled && !l.skipEsLog.Load() {
		l.sendToElasticsearch(entry)
	}
}

// sendToElasticsearch sends the log entry to Elasticsearch
func (l *Logger) sendToElasticsearch(entry LogEntry) {
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	jsonData, err := json.Marshal(entry)
	if err != nil {
		// Log error but don't fail the main logging
		fmt.Printf(`{"severity":"ERROR","message":"Failed to marshal log entry for ES: %s","component":"logger"}%s`, err.Error(), "\n")
		return
	}

	// Use the configured index
	index := l.esConfig.Index
	if index == "" {
		index = common.AppName + "-logs"
	}

	// Send to Elasticsearch
	res, err := l.esClient.Index(
		index,
		strings.NewReader(string(jsonData)),
		l.esClient.Index.WithContext(ctx),
		l.esClient.Index.WithDocumentID(entry.LogID),
		l.esClient.Index.WithRefresh("true"),
	)

	if err != nil {
		count := l.esLogFailureCount.Add(1)
		if count > 5 {
			l.skipEsLog.Store(true)
			fmt.Printf(`{"severity":"WARN","message":"Elasticsearch logging disabled after %d failures, last error: %s","component":"logger"}%s`, count, err.Error(), "\n")
		} else {
			fmt.Printf(`{"severity":"ERROR","message":"Failed to send log to Elasticsearch: %s","component":"logger"}%s`, err.Error(), "\n")
		}
		return
	}
	defer res.Body.Close()

	if res.IsError() {
		count := l.esLogFailureCount.Add(1)
		if count > 5 {
			l.skipEsLog.Store(true)
			fmt.Printf(`{"severity":"WARN","message":"Elasticsearch logging disabled after %d failures, last status: %s","component":"logger"}%s`, count, res.Status(), "\n")
		} else {
			fmt.Printf(`{"severity":"ERROR","message":"Elasticsearch returned error: %s","component":"logger"}%s`, res.Status(), "\n")
		}
	}
}

// getServiceNameOrDefault returns SERVICE_NAME env var or fallback default
func getServiceNameOrDefault() string {
	if serviceName := os.Getenv("SERVICE_NAME"); serviceName != "" {
		return serviceName
	}
	return common.AppName + "-app" // Fallback for safety
}

// Default logger instance - initialized with service name from config
var defaultLogger *Logger = NewLogger(getServiceNameOrDefault())

// InitWithServiceName initializes the default logger with service name from config
func InitWithServiceName(serviceName string) {
	defaultLogger = NewLogger(serviceName)
}

// InitWithServiceNameAndES initializes the default logger with service name and Elasticsearch config
func InitWithServiceNameAndES(serviceName string, esConfig ESConfig) {
	defaultLogger = NewLoggerWithES(serviceName, esConfig)
}

// Package-level logging functions that delegate to the default logger
var (
	// Info logs informational messages using the default logger
	Info = func(component, message string, details map[string]any) {
		defaultLogger.Info(component, message, details)
	}

	// InfoWithAddr logs informational messages with remote address using the default logger
	InfoWithAddr = func(component, message, remoteAddr string, details map[string]any) {
		defaultLogger.InfoWithAddr(component, message, remoteAddr, details)
	}

	// Warn logs warning messages using the default logger
	Warn = func(component, message string, details map[string]any) {
		defaultLogger.Warn(component, message, details)
	}

	// WarnWithAddr logs warning messages with remote address using the default logger
	WarnWithAddr = func(component, message, remoteAddr string, details map[string]any) {
		defaultLogger.WarnWithAddr(component, message, remoteAddr, details)
	}

	// WarnWithDetails logs warning messages with error details using the default logger
	WarnWithDetails = func(component, message, errorDetails string, details map[string]any) {
		defaultLogger.WarnWithDetails(component, message, errorDetails, details)
	}

	// WarnWithAddrAndDetails logs warning messages with remote address and error details using the default logger
	WarnWithAddrAndDetails = func(component, message, remoteAddr, errorDetails string, details map[string]any) {
		defaultLogger.WarnWithAddrAndDetails(component, message, remoteAddr, errorDetails, details)
	}

	// Error logs error messages using the default logger
	Error = func(component, message string, details map[string]any) {
		defaultLogger.Error(component, message, details)
	}

	// ErrorWithAddr logs error messages with remote address using the default logger
	ErrorWithAddr = func(component, message, remoteAddr string, details map[string]any) {
		defaultLogger.ErrorWithAddr(component, message, remoteAddr, details)
	}

	// ErrorWithDetails logs error messages with error details using the default logger
	ErrorWithDetails = func(component, message, errorDetails string, details map[string]any) {
		defaultLogger.ErrorWithDetails(component, message, errorDetails, details)
	}

	// ErrorWithAddrAndDetails logs error messages with remote address and error details using the default logger
	ErrorWithAddrAndDetails = func(component, message, remoteAddr, errorDetails string, details map[string]any) {
		defaultLogger.ErrorWithAddrAndDetails(component, message, remoteAddr, errorDetails, details)
	}

	// FatalWithDetails logs fatal messages with error details and exits the application using the default logger
	FatalWithDetails = func(component, message, errorDetails string, details map[string]any) {
		defaultLogger.ErrorWithDetails(component, message, errorDetails, details)
		os.Exit(1)
	}
)
