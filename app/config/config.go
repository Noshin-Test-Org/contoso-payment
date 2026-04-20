package config

import (
	"os"
	"strconv"
	"time"

	"contoso-payment/common"
)

type Config struct {
	Server           ServerConfig
	Database         DatabaseConfig
	Payment          PaymentConfig
	GCS              GCSConfig
	CommonGCS        CommonGCSConfig
	AzureBlob        AzureBlobConfig
	Elasticsearch    ElasticsearchConfig
	PubSub           PubSubConfig
	Bigtable         BigtableConfig
	Spanner          SpannerConfig
	KMS              KMSConfig
	Sardine          SardineConfig
	ServiceName        string
	NumWorkerObjects   int    // number of Worker objects to create in worker mode
	ContosoCommonURL   string // base URL for the contoso-common service
	PaymentAppURL      string // base URL for the payment app (web mode) service
	PodNamespace       string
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
	PoolSize int // max open connections per pod; 0 = unlimited (default)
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

type CommonGCSConfig struct {
	BucketName      string
	CredentialsFile string
}

type AzureBlobConfig struct {
	AccountName         string
	TenantID            string
	ClientID            string
	Audience            string
	ContainerName       string
	PaymentResponsePath string
}

type ElasticsearchConfig struct {
	Host     string
	Port     string
	User     string
	Password string
	Index    string
	Enabled  bool
}

type PubSubConfig struct {
	TopicName        string
	SubscriptionName string
	ProjectID        string
	Enabled          bool
}

type BigtableConfig struct {
	InstanceName string
	TableName    string
	ProjectID    string
	// CredentialsFile string
	Enabled bool
}

type SpannerConfig struct {
	InstanceName string
	DatabaseName string
	ProjectID    string
	Enabled      bool
}

type KMSConfig struct {
	ProjectID string
	Location  string
	KeyRing   string
	CryptoKey string
	Enabled   bool
}

type SardineConfig struct {
	APIKey         string
	BaseURL        string
	BlockThreshold float64
	Enabled        bool
}

// Load loads and validates the application configuration from environment variables
func Load() *Config {
	cfg := &Config{
		Server: ServerConfig{
			Port: getEnvDefault("PORT", "8080"),
		},
		Database: DatabaseConfig{
			Host:     getEnvDefault("DB_HOST", "127.0.0.1"),
			Port:     getEnvDefault("DB_PORT", "5432"),
			User:     os.Getenv("DB_USER"),
			Password: os.Getenv("DB_PASSWORD"),
			Database: os.Getenv("DB_NAME"),
			SSLMode:  getEnvDefault("DB_SSLMODE", "disable"),
			PoolSize: getEnvIntDefault("DB_POOL_SIZE", 0),
		},
		Payment: PaymentConfig{
			ProcessorURL:     getEnvDefault("PAYMENT_PROCESSOR_URL", "http://fake-processor:8080"),
			ProcessorTimeout: getEnvDurationDefault("PAYMENT_PROCESSOR_TIMEOUT", 30*time.Second),
		},
		GCS: GCSConfig{
			BucketName:          os.Getenv("GCS_BUCKET_NAME"),
			CredentialsFile:     os.Getenv("GOOGLE_APPLICATION_CREDENTIALS"),
			ProjectID:           getEnvDefault("GCS_PROJECT_ID", ""),
			PaymentResponsePath: getEnvDefault("GCS_PAYMENT_RESPONSE_PATH", "payment-responses"),
		},
		CommonGCS: CommonGCSConfig{
			BucketName:      os.Getenv("COMMON_GCS_BUCKET_NAME"),
			CredentialsFile: os.Getenv("GOOGLE_APPLICATION_CREDENTIALS"),
		},
		AzureBlob: AzureBlobConfig{
			AccountName:         os.Getenv("AZURE_STORAGE_ACCOUNT_NAME"),
			TenantID:            os.Getenv("AZURE_TENANT_ID"),
			ClientID:            os.Getenv("AZURE_CLIENT_ID"),
			Audience:            os.Getenv("AZURE_AUDIENCE"),
			ContainerName:       os.Getenv("AZURE_STORAGE_CONTAINER_NAME"),
			PaymentResponsePath: getEnvDefault("AZURE_PAYMENT_RESPONSE_PATH", "payment-responses"),
		},
		Elasticsearch: ElasticsearchConfig{
			Host:     getEnvDefault("ELASTICSEARCH_HOST", ""),
			Port:     getEnvDefault("ELASTICSEARCH_PORT", "443"),
			User:     getEnvDefault("ELASTICSEARCH_USER", ""),
			Password: getEnvDefault("ELASTICSEARCH_PASSWORD", ""),
			Index:    getEnvDefault("ELASTICSEARCH_INDEX", common.AppName+"-logs"),
			Enabled:  getEnvDefault("ELASTICSEARCH_ENABLED", "true") == "true",
		},
		PubSub: PubSubConfig{
			TopicName:        os.Getenv("PUBSUB_TOPIC_NAME"),
			SubscriptionName: os.Getenv("PUBSUB_SUBSCRIPTION_NAME"),
			ProjectID:        os.Getenv("PUBSUB_PROJECT_ID"),
			Enabled:          os.Getenv("PUBSUB_TOPIC_NAME") != "" && os.Getenv("PUBSUB_SUBSCRIPTION_NAME") != "",
		},
		Bigtable: BigtableConfig{
			InstanceName: os.Getenv("BIGTABLE_INSTANCE_NAME"),
			TableName:    os.Getenv("BIGTABLE_TABLE_NAME"),
			ProjectID:    getEnvDefault("BIGTABLE_PROJECT_ID", ""),
			// CredentialsFile: os.Getenv("GOOGLE_APPLICATION_CREDENTIALS"),
			Enabled: os.Getenv("BIGTABLE_INSTANCE_NAME") != "" && os.Getenv("BIGTABLE_TABLE_NAME") != "",
		},
		Spanner: SpannerConfig{
			InstanceName: os.Getenv("SPANNER_INSTANCE_NAME"),
			DatabaseName: os.Getenv("SPANNER_DATABASE_NAME"),
			ProjectID:    getEnvDefault("SPANNER_PROJECT_ID", ""),
			Enabled:      os.Getenv("SPANNER_INSTANCE_NAME") != "" && os.Getenv("SPANNER_DATABASE_NAME") != "",
		},
		KMS: KMSConfig{
			ProjectID: getEnvDefault("KMS_PROJECT_ID", ""),
			Location:  getEnvDefault("KMS_LOCATION", "us-central1"),
			KeyRing:   os.Getenv("KMS_KEYRING_NAME"),
			CryptoKey: os.Getenv("KMS_CRYPTO_KEY_NAME"),
			Enabled:   os.Getenv("KMS_KEYRING_NAME") != "" && os.Getenv("KMS_CRYPTO_KEY_NAME") != "",
		},
		Sardine: SardineConfig{
			APIKey:         os.Getenv("SARDINE_API_KEY"),
			BaseURL:        getEnvDefault("SARDINE_BASE_URL", "https://api.sardine.ai"),
			BlockThreshold: getEnvFloatDefault("SARDINE_BLOCK_THRESHOLD", 75.0),
			Enabled:        os.Getenv("SARDINE_API_KEY") != "",
		},
		ServiceName:      os.Getenv("SERVICE_NAME"),
		NumWorkerObjects: getEnvIntDefault("NUM_WORKER_OBJECTS", 0),
		ContosoCommonURL: os.Getenv("CONTOSO_COMMON_URL"),
		PaymentAppURL:    os.Getenv("CONTOSO_PAYMENT_URL"),
		PodNamespace:     os.Getenv("POD_NAMESPACE"),
	}

	// Validate mandatory fields
	if cfg.ServiceName == "" {
		panic("SERVICE_NAME environment variable is mandatory and must be provided")
	}

	return cfg
}

func getEnvDefault(key, defaultValue string) string {
	if value := os.Getenv(key); value != "" {
		return value
	}
	return defaultValue
}

func getEnvIntDefault(key string, defaultValue int) int {
	if value := os.Getenv(key); value != "" {
		if i, err := strconv.Atoi(value); err == nil {
			return i
		}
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

func getEnvFloatDefault(key string, defaultValue float64) float64 {
	if value := os.Getenv(key); value != "" {
		if f, err := strconv.ParseFloat(value, 64); err == nil {
			return f
		}
	}
	return defaultValue
}
