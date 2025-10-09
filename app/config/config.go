package config

import (
	"os"
	"time"
)

type Config struct {
	Server   ServerConfig
	Database DatabaseConfig
	Payment  PaymentConfig
	GCS      GCSConfig
}

type ServerConfig struct {
	Port string
}

type DatabaseConfig struct {
	Host     string
	Port     string
	User     string
	Password string
	Database string
	SSLMode  string
}

type PaymentConfig struct {
	ProcessorURL     string
	ProcessorTimeout time.Duration
}

type GCSConfig struct {
	BucketName          string
	CredentialsFile     string
	ProjectID           string
	PaymentResponsePath string
}

func Load() *Config {
	return &Config{
		Server: ServerConfig{
			Port: getEnvDefault("PORT", "8080"),
		},
		Database: DatabaseConfig{
			Host:     getEnvDefault("DB_HOST", "127.0.0.1"),
			Port:     getEnvDefault("DB_PORT", "5432"),
			User:     getEnvDefault("DB_USER", "postgres"),
			Password: os.Getenv("DB_PASSWORD"),
			Database: getEnvDefault("DB_NAME", "postgres"),
			SSLMode:  getEnvDefault("DB_SSLMODE", "disable"),
		},
		Payment: PaymentConfig{
			ProcessorURL:     getEnvDefault("PAYMENT_PROCESSOR_URL", "http://fake-processor:8080"),
			ProcessorTimeout: getEnvDurationDefault("PAYMENT_PROCESSOR_TIMEOUT", 30*time.Second),
		},
		GCS: GCSConfig{
			BucketName:          getEnvDefault("GCS_BUCKET_NAME", "payment-responses"),
			CredentialsFile:     os.Getenv("GOOGLE_APPLICATION_CREDENTIALS"),
			ProjectID:           getEnvDefault("GCS_PROJECT_ID", ""),
			PaymentResponsePath: getEnvDefault("GCS_PAYMENT_RESPONSE_PATH", "payment-responses"),
		},
	}
}

func getEnvDefault(key, defaultValue string) string {
	if value := os.Getenv(key); value != "" {
		return value
	}
	return defaultValue
}

func getEnvDurationDefault(key string, defaultValue time.Duration) time.Duration {
	if value := os.Getenv(key); value != "" {
		if duration, err := time.ParseDuration(value); err == nil {
			return duration
		}
	}
	return defaultValue
}
