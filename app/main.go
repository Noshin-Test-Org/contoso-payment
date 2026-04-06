package main

import (
	"context"
	"database/sql"
	"fmt"
	"net/http"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
	_ "github.com/lib/pq"
	"github.com/prometheus/client_golang/prometheus/promhttp"

	"contoso-payment/config"
	"contoso-payment/handler"
	"contoso-payment/logging"
	"contoso-payment/metrics"
	"contoso-payment/repository"
	"contoso-payment/service"
)

func main() {
	logging.Info("startup", "Starting RCA E2E Payment Service", nil)

	// Load configuration
	cfg := config.Load()
	logging.Info("config", "Configuration loaded", map[string]any{
		"server_port":      cfg.Server.Port,
		"db_host":          cfg.Database.Host,
		"db_port":          cfg.Database.Port,
		"db_name":          cfg.Database.Database,
		"gcs_bucket":       cfg.GCS.BucketName,
		"gcs_project":      cfg.GCS.ProjectID,
		"pubsub_topic":     cfg.PubSub.TopicName,
		"pubsub_sub":       cfg.PubSub.SubscriptionName,
		"pubsub_project":   cfg.PubSub.ProjectID,
		"pubsub_enabled":   cfg.PubSub.Enabled,
		"bigtable_enabled": cfg.Bigtable.Enabled,
		"spanner_enabled":  cfg.Spanner.Enabled,
		"kms_enabled":      cfg.KMS.Enabled,
		"azure_container":  cfg.AzureBlob.ContainerName,
		"azure_configured": cfg.AzureBlob.AccountName != "" && cfg.AzureBlob.ContainerName != "" && cfg.AzureBlob.TenantID != "" && cfg.AzureBlob.ClientID != "" && cfg.AzureBlob.Audience != "",
	})

	// Initialize metrics
	metrics.Init()

	// Initialize logging with service name and Elasticsearch config
	esConfig := logging.ESConfig{
		Host:     cfg.Elasticsearch.Host,
		Port:     cfg.Elasticsearch.Port,
		User:     cfg.Elasticsearch.User,
		Password: cfg.Elasticsearch.Password,
		Index:    cfg.Elasticsearch.Index,
		Enabled:  cfg.Elasticsearch.Enabled,
	}
	logging.InitWithServiceNameAndES(cfg.ServiceName, esConfig)
	logging.Info("metrics", "Prometheus metrics initialized successfully", nil)

	// Initialize database
	db := mustInitDB(cfg)
	if cfg.Database.PoolSize > 0 {
		db.SetMaxOpenConns(cfg.Database.PoolSize)
		logging.Info("database", "Connection pool size configured", map[string]any{
			"pool_size": cfg.Database.PoolSize,
		})
	}
	defer func() {
		if db != nil {
			logging.Info("database", "Closing database connection", nil)
			_ = db.Close()
		}
	}()
	logging.Info("database", "Database connection established successfully", nil)

	// Run database migrations
	logging.Info("migration", "Running database migrations", nil)
	if err := repository.RunMigrations(db); err != nil {
		logging.FatalWithDetails("migration", "Failed to run migrations", err.Error(), nil)
	}
	logging.Info("migration", "Database migrations completed successfully", nil)

	// Initialize repositories
	logging.Info("repository", "Initializing payment repository", nil)
	paymentRepo := repository.NewPaymentRepository(db)

	// Initialize services
	logging.Info("service", "Initializing payment processor service", nil)
	processor := service.NewPaymentProcessor(&cfg.Payment)

	// Initialize GCS service (optional, gracefully handle errors)
	var gcsService *service.GCSService
	if cfg.GCS.BucketName != "" {
		logging.Info("gcs", "Initializing GCS service", map[string]any{"bucket": cfg.GCS.BucketName})
		var err error
		gcsService, err = service.NewGCSService(context.Background(), &cfg.GCS)
		if err != nil {
			logging.ErrorWithDetails("gcs", "Failed to initialize GCS service", err.Error(), map[string]any{
				"bucket": cfg.GCS.BucketName,
			})
		} else {
			// Test GCS connection
			if err := gcsService.TestConnection(context.Background()); err != nil {
				logging.ErrorWithDetails("gcs", "GCS connection test failed", err.Error(), map[string]any{
					"bucket": cfg.GCS.BucketName,
				})
			} else {
				logging.Info("gcs", "GCS service initialized and tested successfully", nil)
			}
		}
	} else {
		logging.Info("gcs", "GCS bucket not configured, payment responses will not be saved to GCS", nil)
	}

	// Initialize CommonGCS service (optional, gracefully handle errors)
	var commonGCSService *service.CommonGCSService
	if cfg.CommonGCS.BucketName != "" {
		logging.Info("common_gcs", "Initializing CommonGCS service", map[string]any{"bucket": cfg.CommonGCS.BucketName})
		var err error
		commonGCSService, err = service.NewCommonGCSService(context.Background(), &cfg.CommonGCS)
		if err != nil {
			logging.ErrorWithDetails("common_gcs", "Failed to initialize CommonGCS service", err.Error(), map[string]any{
				"bucket": cfg.CommonGCS.BucketName,
			})
		} else {
			logging.Info("common_gcs", "CommonGCS service initialized successfully", nil)
		}
	} else {
		logging.Info("common_gcs", "Common GCS bucket not configured, common-objects endpoint will not be available", nil)
	}

	// Initialize Azure Blob Storage service (optional, gracefully handle errors)
	var azureBlobService *service.AzureBlobService
	if cfg.AzureBlob.AccountName != "" && cfg.AzureBlob.ContainerName != "" && cfg.AzureBlob.TenantID != "" && cfg.AzureBlob.ClientID != "" && cfg.AzureBlob.Audience != "" {
		logging.Info("azure_blob", "Initializing Azure Blob Storage service", map[string]any{
			"container":    cfg.AzureBlob.ContainerName,
			"account_name": cfg.AzureBlob.AccountName,
			"tenant_id":    cfg.AzureBlob.TenantID,
			"client_id":    cfg.AzureBlob.ClientID,
			"audience":     cfg.AzureBlob.Audience,
		})
		var err error
		azureBlobService, err = service.NewAzureBlobService(context.Background(), &cfg.AzureBlob)
		if err != nil {
			logging.ErrorWithDetails("azure_blob", "Failed to initialize Azure Blob Storage service", err.Error(), map[string]any{
				"container":    cfg.AzureBlob.ContainerName,
				"account_name": cfg.AzureBlob.AccountName,
				"tenant_id":    cfg.AzureBlob.TenantID,
				"client_id":    cfg.AzureBlob.ClientID,
				"audience":     cfg.AzureBlob.Audience,
			})
		} else {
			// Test Azure Blob Storage connection
			if err := azureBlobService.TestConnection(context.Background()); err != nil {
				logging.ErrorWithDetails("azure_blob", "Azure Blob Storage connection test failed", err.Error(), map[string]any{
					"container":    cfg.AzureBlob.ContainerName,
					"account_name": cfg.AzureBlob.AccountName,
					"tenant_id":    cfg.AzureBlob.TenantID,
					"client_id":    cfg.AzureBlob.ClientID,
					"audience":     cfg.AzureBlob.Audience,
				})
			} else {
				logging.Info("azure_blob", "Azure Blob Storage service initialized and tested successfully", nil)
			}
		}
	} else {
		logging.Info("azure_blob", "Azure Blob Storage not configured, payment responses will not be saved to Azure Blob Storage", nil)
	}

	// Initialize Pub/Sub service (optional, gracefully handle errors)
	var pubsubService *service.PubSubService
	if cfg.PubSub.Enabled {
		logging.Info("pubsub", "Initializing Pub/Sub service", map[string]any{
			"topic_name":        cfg.PubSub.TopicName,
			"subscription_name": cfg.PubSub.SubscriptionName,
			"project_id":        cfg.PubSub.ProjectID,
		})
		var err error
		pubsubService, err = service.NewPubSubService(context.Background(), &cfg.PubSub)
		if err != nil {
			logging.ErrorWithDetails("pubsub", "Failed to initialize Pub/Sub service", err.Error(), map[string]any{
				"topic_name":        cfg.PubSub.TopicName,
				"subscription_name": cfg.PubSub.SubscriptionName,
			})
		} else {
			// Test Pub/Sub connection
			if err := pubsubService.TestConnection(context.Background()); err != nil {
				logging.ErrorWithDetails("pubsub", "Pub/Sub connection test failed", err.Error(), map[string]any{
					"topic_name":        cfg.PubSub.TopicName,
					"subscription_name": cfg.PubSub.SubscriptionName,
				})
			} else {
				logging.Info("pubsub", "Pub/Sub service initialized and tested successfully", nil)

				// Send test message on startup
				if err := pubsubService.SendTestMessage(context.Background(), cfg.ServiceName); err != nil {
					logging.ErrorWithDetails("pubsub", "Failed to send test message", err.Error(), nil)
				}

				// Start message consumer in a goroutine
				go func() {
					if err := pubsubService.StartMessageConsumer(context.Background(), cfg.ServiceName); err != nil {
						logging.ErrorWithDetails("pubsub", "Message consumer failed", err.Error(), nil)
					}
				}()
			}
		}
	} else {
		logging.Info("pubsub", "Pub/Sub not configured, messaging features will not be available", nil)
	}

	// Initialize Bigtable service (optional, gracefully handle errors)
	var bigtableService *service.BigtableService
	if cfg.Bigtable.Enabled {
		logging.Info("bigtable", "Initializing Bigtable service", map[string]any{
			"instance_name": cfg.Bigtable.InstanceName,
			"table_name":    cfg.Bigtable.TableName,
			"project_id":    cfg.Bigtable.ProjectID,
		})
		var err error
		bigtableService, err = service.NewBigtableService(context.Background(), &cfg.Bigtable)
		if err != nil {
			logging.ErrorWithDetails("bigtable", "Failed to initialize Bigtable service", err.Error(), map[string]any{
				"instance_name": cfg.Bigtable.InstanceName,
				"table_name":    cfg.Bigtable.TableName,
			})
		} else {
			// Test Bigtable connection
			if err := bigtableService.TestConnection(context.Background()); err != nil {
				logging.ErrorWithDetails("bigtable", "Bigtable connection test failed", err.Error(), map[string]any{
					"instance_name": cfg.Bigtable.InstanceName,
					"table_name":    cfg.Bigtable.TableName,
				})
			} else {
				logging.Info("bigtable", "Bigtable service initialized and tested successfully", nil)
			}
		}
	} else {
		logging.Info("bigtable", "Bigtable not configured, event storage features will not be available", nil)
	}

	// Initialize Spanner service (optional, gracefully handle errors)
	var spannerService *service.SpannerService
	if cfg.Spanner.Enabled {
		logging.Info("spanner", "Initializing Spanner service", map[string]any{
			"instance_name": cfg.Spanner.InstanceName,
			"database_name": cfg.Spanner.DatabaseName,
			"project_id":    cfg.Spanner.ProjectID,
		})
		var err error
		spannerService, err = service.NewSpannerService(context.Background(), &cfg.Spanner)
		if err != nil {
			logging.ErrorWithDetails("spanner", "Failed to initialize Spanner service", err.Error(), map[string]any{
				"instance_name": cfg.Spanner.InstanceName,
				"database_name": cfg.Spanner.DatabaseName,
			})
		} else {
			// Test Spanner connection
			if err := spannerService.TestConnection(context.Background()); err != nil {
				logging.ErrorWithDetails("spanner", "Spanner connection test failed", err.Error(), map[string]any{
					"instance_name": cfg.Spanner.InstanceName,
					"database_name": cfg.Spanner.DatabaseName,
				})
			} else {
				logging.Info("spanner", "Spanner service initialized and tested successfully", nil)
			}
		}
	} else {
		logging.Info("spanner", "Spanner not configured, Spanner storage features will not be available", nil)
	}

	// Initialize KMS service (optional, gracefully handle errors)
	var kmsService *service.KMSService
	if cfg.KMS.Enabled {
		logging.Info("kms", "Initializing KMS service", map[string]any{
			"keyring":    cfg.KMS.KeyRing,
			"crypto_key": cfg.KMS.CryptoKey,
			"location":   cfg.KMS.Location,
			"project_id": cfg.KMS.ProjectID,
		})
		var err error
		kmsService, err = service.NewKMSService(context.Background(), &cfg.KMS)
		if err != nil {
			logging.ErrorWithDetails("kms", "Failed to initialize KMS service", err.Error(), map[string]any{
				"keyring":    cfg.KMS.KeyRing,
				"crypto_key": cfg.KMS.CryptoKey,
			})
		} else {
			// Test KMS connection
			if err := kmsService.TestConnection(context.Background()); err != nil {
				logging.ErrorWithDetails("kms", "KMS connection test failed", err.Error(), map[string]any{
					"keyring":    cfg.KMS.KeyRing,
					"crypto_key": cfg.KMS.CryptoKey,
				})
			} else {
				logging.Info("kms", "KMS service initialized and tested successfully", nil)
			}
		}
	} else {
		logging.Info("kms", "KMS not configured, encryption features will not be available", nil)
	}

	// Initialize Sardine fraud detection service (optional, gracefully handle errors)
	var sardineService *service.SardineService
	if cfg.Sardine.Enabled {
		logging.Info("sardine", "Initializing Sardine fraud detection service", map[string]any{
			"base_url": cfg.Sardine.BaseURL,
		})
		var err error
		sardineService, err = service.NewSardineService(&cfg.Sardine)
		if err != nil {
			logging.ErrorWithDetails("sardine", "Failed to initialize Sardine service", err.Error(), nil)
		} else {
			if err := sardineService.TestConnection(context.Background()); err != nil {
				logging.ErrorWithDetails("sardine", "Sardine connection test failed", err.Error(), nil)
			} else {
				logging.Info("sardine", "Sardine fraud detection service initialized successfully", nil)
			}
		}
	} else {
		logging.Info("sardine", "Sardine not configured, fraud screening will not be available", nil)
	}

	logging.Info("service", "Initializing payment service", nil)
	paymentService := service.NewPaymentService(paymentRepo, processor, gcsService, azureBlobService, pubsubService, bigtableService, spannerService, kmsService, sardineService, cfg.ServiceName)

	// Ensure GCS, Azure Blob Storage,, Pub/Sub, Bigtable, Spanner, and KMS clients are closed on shutdown
	defer func() {
		if commonGCSService != nil {
			logging.Info("common_gcs", "Closing CommonGCS service connection", nil)
			_ = commonGCSService.Close()
		}
		if gcsService != nil {
			logging.Info("gcs", "Closing GCS service connection", nil)
			_ = gcsService.Close()
		}
		if azureBlobService != nil {
			logging.Info("azure_blob", "Closing Azure Blob Storage service connection", nil)
			_ = azureBlobService.Close()
		}
		if pubsubService != nil {
			logging.Info("pubsub", "Closing Pub/Sub service connection", nil)
			_ = pubsubService.Close()
		}
		if bigtableService != nil {
			logging.Info("bigtable", "Closing Bigtable service connection", nil)
			_ = bigtableService.Close()
		}
		if spannerService != nil {
			logging.Info("spanner", "Closing Spanner service connection", nil)
			_ = spannerService.Close()
		}
		if kmsService != nil {
			logging.Info("kms", "Closing KMS service connection", nil)
			_ = kmsService.Close()
		}
	}()

	// Initialize handlers
	logging.Info("handler", "Initializing payment HTTP handlers", nil)
	paymentHandler := handler.NewPaymentHandler(paymentService)
	commonGCSHandler := handler.NewCommonGCSHandler(commonGCSService)

	// Setup router
	logging.Info("router", "Setting up HTTP router and middleware", nil)
	router := chi.NewRouter()

	// Middleware
	router.Use(middleware.Recoverer)
	router.Use(middleware.Timeout(60 * time.Second))

	// Health check endpoint
	router.Get("/healthz", func(w http.ResponseWriter, r *http.Request) {
		logging.InfoWithAddr("health", "Health check request", r.RemoteAddr, nil)
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"status":"ok","service":"payment-service"}`))
	})

	// Metrics endpoint
	router.Handle("/metrics", promhttp.Handler())

	// Payment endpoints
	logging.Info("router", "Registering payment API endpoints", nil)
	router.Post("/make-payment", paymentHandler.MakePayment)
	router.Get("/payments/{id}", paymentHandler.GetPayment)
	router.Get("/payments/{id}/verify", paymentHandler.VerifyPayment)
	router.Get("/payments", paymentHandler.ListPayments)
	router.Get("/common-objects", commonGCSHandler.ListObjects) // test/demo endpoint, intentionally unauthenticated

	// Start server
	addr := ":" + cfg.Server.Port
	logging.Info("server", "Payment service ready", map[string]any{
		"address": addr,
		"endpoints": []string{
			"POST /make-payment - Process new payment",
			"GET /payments - List payments",
			"GET /payments/{id} - Get payment details",
			"GET /payments/{id}/verify - Cross-store payment verification",
			"GET /common-objects - List objects in contoso-common GCS bucket",
			"GET /healthz - Health check",
			"GET /metrics - Prometheus metrics",
		},
	})

	if err := http.ListenAndServe(addr, router); err != nil {
		logging.FatalWithDetails("server", "Payment service failed to start", err.Error(), map[string]any{
			"address": addr,
		})
	}
}

func mustInitDB(cfg *config.Config) *sql.DB {
	dsn := fmt.Sprintf("host=%s port=%s user=%s password=%s dbname=%s sslmode=%s",
		cfg.Database.Host,
		cfg.Database.Port,
		cfg.Database.User,
		cfg.Database.Password,
		cfg.Database.Database,
		cfg.Database.SSLMode,
	)

	db, err := sql.Open("postgres", dsn)
	if err != nil {
		logging.FatalWithDetails("database", "Failed to open database connection", err.Error(), nil)
	}

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()

	if err := db.PingContext(ctx); err != nil {
		logging.FatalWithDetails("database", "Failed to connect to database", err.Error(), nil)
	}

	logging.Info("database", "Database connection established successfully", nil)
	return db
}
