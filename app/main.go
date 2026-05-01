package main

import (
	"context"
	"database/sql"
	"encoding/json"
	"flag"
	"fmt"
	"net/http"
	"strconv"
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
	appMode := flag.String("app-mode", "web", "Application mode: web or worker")
	flag.Parse()

	if *appMode != "web" && *appMode != "worker" && *appMode != "reconcile" {
		panic(fmt.Sprintf("invalid --app-mode %q: must be 'web', 'worker', or 'reconcile'", *appMode))
	}

	logging.Info("startup", fmt.Sprintf("Starting contoso-payment service with app_mode: %s", *appMode), nil)

	// Load configuration
	cfg := config.Load()
	logging.Info("config", "Configuration loaded", map[string]any{
		"app_mode":         *appMode,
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

	switch *appMode {
	case "web":
		runWeb(cfg)
	case "worker":
		runWorker(cfg)
	case "reconcile":
		runReconcile(cfg)
	}
}

func runWeb(cfg *config.Config) {
	// Initialize database
	db := mustInitDB(cfg)
	if cfg.Database.PoolSize > 0 {
		db.SetMaxOpenConns(cfg.Database.PoolSize)
		logging.Info("database", "Connection pool size configured", map[string]any{
			"pool_size": cfg.Database.PoolSize,
		})
	}
	metrics.InitDBMetrics(db)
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

	// Seed perf_test_data in the background — 3M rows takes a while on db-f1-micro
	go func() {
		logging.Info("repository", "Seeding perf test data in background", map[string]any{"series_size": 3000000})
		if err := paymentRepo.InitPerfTestData(3000000); err != nil {
			logging.ErrorWithDetails("repository", "Failed to seed perf test data", err.Error(), nil)
			return
		}
		logging.Info("repository", "Perf test data ready", map[string]any{"series_size": 3000000})
	}()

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
			if err := pubsubService.TestConnection(context.Background()); err != nil {
				logging.ErrorWithDetails("pubsub", "Pub/Sub connection test failed", err.Error(), map[string]any{
					"topic_name":        cfg.PubSub.TopicName,
					"subscription_name": cfg.PubSub.SubscriptionName,
				})
			} else {
				logging.Info("pubsub", "Pub/Sub service initialized and tested successfully", nil)

				if err := pubsubService.SendTestMessage(context.Background(), cfg.ServiceName); err != nil {
					logging.ErrorWithDetails("pubsub", "Failed to send test message", err.Error(), nil)
				}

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

	// Initialize K8s reconciliation monitor (optional, only works in-cluster)
	var reconciliationMonitor *service.K8sReconciliationMonitor
	if cfg.PodNamespace != "" {
		cronJobName := cfg.ServiceName + "-reconcile"
		var err error
		reconciliationMonitor, err = service.NewK8sReconciliationMonitor(cfg.PodNamespace, cronJobName)
		if err != nil {
			logging.ErrorWithDetails("k8s_monitor", "K8s reconciliation monitor not available", err.Error(), nil)
		} else {
			logging.Info("k8s_monitor", "K8s reconciliation monitor initialized", map[string]any{
				"namespace":    cfg.PodNamespace,
				"cronjob_name": cronJobName,
			})
		}
	} else {
		logging.Info("k8s_monitor", "POD_NAMESPACE not set, reconciliation monitor disabled", nil)
	}

	logging.Info("service", "Initializing payment service", nil)
	paymentService := service.NewPaymentService(paymentRepo, processor, gcsService, azureBlobService, pubsubService, bigtableService, spannerService, kmsService, sardineService, cfg.ServiceName, cfg.Sardine.BlockThreshold)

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
	adminHandler := handler.NewAdminHandler(reconciliationMonitor)

	// Setup router
	logging.Info("router", "Setting up HTTP router and middleware", nil)
	router := chi.NewRouter()

	router.Use(middleware.Recoverer)
	router.Use(middleware.Timeout(60 * time.Second))

	router.Get("/healthz", func(w http.ResponseWriter, r *http.Request) {
		logging.InfoWithAddr("health", "Health check request", r.RemoteAddr, nil)
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"status":"ok","service":"payment-service"}`))
	})

	router.Handle("/metrics", promhttp.Handler())

	logging.Info("router", "Registering payment API endpoints", nil)
	router.Post("/make-payment", paymentHandler.MakePayment)
	router.Get("/payments/{id}", paymentHandler.GetPayment)
	router.Get("/payments/{id}/verify", paymentHandler.VerifyPayment)
	router.Get("/payments", paymentHandler.ListPayments)
	router.Get("/payments_slow", paymentHandler.ListPaymentsSlow)
	router.Get("/count_amount", paymentHandler.CountAmount)
	router.Get("/common-objects", commonGCSHandler.ListObjects)
	router.Get("/admin/reconciliation-status", adminHandler.GetReconciliationStatus)

	addr := ":" + cfg.Server.Port
	logging.Info("server", "Payment service ready", map[string]any{
		"address": addr,
		"endpoints": []string{
			"POST /make-payment - Process new payment",
			"GET /payments - List payments",
			"GET /payments/{id} - Get payment details",
			"GET /payments/{id}/verify - Cross-store payment verification",
			"GET /common-objects - List objects in contoso-common GCS bucket",
			"GET /admin/reconciliation-status - Reconciliation CronJob status",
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

func fetchFeatureFlagInt(contosoCommonURL, flagName string) int {
	url := contosoCommonURL + "/feature-flags/" + flagName
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		logging.FatalWithDetails("worker", fmt.Sprintf("Failed to build request for %s feature flag", flagName), err.Error(), map[string]any{"url": url})
	}

	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		logging.FatalWithDetails("worker", fmt.Sprintf("Failed to fetch %s feature flag", flagName), err.Error(), map[string]any{"url": url})
	}
	defer resp.Body.Close()

	var payload struct {
		Value string `json:"value"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&payload); err != nil {
		logging.FatalWithDetails("worker", fmt.Sprintf("Failed to decode %s feature flag response", flagName), err.Error(), nil)
	}

	logging.Info("worker", fmt.Sprintf("FeatureFlag %s=\"%s\"", flagName, payload.Value), nil)

	val, err := strconv.Atoi(payload.Value)
	if err != nil || val <= 0 {
		logging.FatalWithDetails("worker", fmt.Sprintf("Invalid %s value from contoso-common", flagName), fmt.Sprintf("value=%q", payload.Value), nil)
	}

	return val
}

func runWorker(cfg *config.Config) {
	if cfg.NumWorkerObjects < 0 {
		logging.FatalWithDetails("worker", "Invalid number of worker objects", fmt.Sprintf("num_worker_objects must be greater than or equal to 0, got %d", cfg.NumWorkerObjects), nil)
	}
	if cfg.ContosoCommonURL == "" {
		logging.FatalWithDetails("worker", "CONTOSO_COMMON_URL is required in worker mode", "", nil)
	}
	if cfg.PaymentAppURL == "" {
		logging.FatalWithDetails("worker", "CONTOSO_PAYMENT_URL is required in worker mode", "", nil)
	}

	// Health endpoint for liveness/readiness probes
	go func() {
		mux := http.NewServeMux()
		mux.HandleFunc("/healthz", func(w http.ResponseWriter, r *http.Request) {
			w.Header().Set("Content-Type", "application/json")
			w.WriteHeader(http.StatusOK)
			_, _ = w.Write([]byte(`{"status":"ok","service":"payment-worker"}`))
		})
		addr := ":" + cfg.Server.Port
		logging.Info("worker", "Worker health server listening", map[string]any{"address": addr})
		if err := http.ListenAndServe(addr, mux); err != nil {
			logging.FatalWithDetails("worker", "Worker health server failed", err.Error(), nil)
		}
	}()

	logging.Info("worker", fmt.Sprintf("Fetching feature flags from %s", cfg.ContosoCommonURL), nil)

	memoryMiB := fetchFeatureFlagInt(cfg.ContosoCommonURL, "WorkerMemoryMiB")
	sleepMs := fetchFeatureFlagInt(cfg.ContosoCommonURL, "WorkerSleepMs")
	cpuIterations := fetchFeatureFlagInt(cfg.ContosoCommonURL, "WorkerCPUIterations")
	restCallsPerIteration := fetchFeatureFlagInt(cfg.ContosoCommonURL, "WorkerRESTCallsPerIteration")
	sqlSleepInMs := fetchFeatureFlagInt(cfg.ContosoCommonURL, "SqlSleepInMs")
	countAmountCallsPerIteration := 10 // fetchFeatureFlagInt(cfg.ContosoCommonURL, "CountAmountCallsPerIteration")

	logging.Info("worker", fmt.Sprintf("Worker starting service=%s num_worker_objects=%d memory_mib=%d sleep_ms=%d cpu_iterations=%d rest_calls_per_iteration=%d sql_sleep_in_ms=%d count_amount_calls_per_iteration=%d", cfg.ServiceName, cfg.NumWorkerObjects, memoryMiB, sleepMs, cpuIterations, restCallsPerIteration, sqlSleepInMs, countAmountCallsPerIteration), nil)

	workers := make([]*service.Worker, cfg.NumWorkerObjects)
	for i := range workers {
		workers[i] = service.NewWorker(memoryMiB, sleepMs, cpuIterations)
		logging.Info("worker", fmt.Sprintf("Worker #%d created", i), nil)
	}

	httpClient := &http.Client{Timeout: 2 * time.Second}
	paymentsURL := fmt.Sprintf("%s/payments_slow?sleep_in_ms=%d", cfg.PaymentAppURL, sqlSleepInMs)
	countAmountURL := fmt.Sprintf("%s/count_amount", cfg.PaymentAppURL)

	var restSuccessCount, restFailureCount int
	var restLastErr error
	var countAmountSuccessCount, countAmountFailureCount int
	var countAmountLastErr error
	restLogTicker := time.NewTicker(time.Minute)
	defer restLogTicker.Stop()

	for {
		// Touch every worker's buffer on each heartbeat to keep pages resident
		// in physical memory (working set). The Go runtime may otherwise advise
		// the kernel that GC-scanned pages are reclaimable (MADV_FREE/DONTNEED),
		// causing working_set_bytes to drop even though the memory is allocated.
		for _, w := range workers {
			w.Touch()
			w.Crunch()
		}

		for i := 0; i < restCallsPerIteration; i++ {
			resp, err := httpClient.Get(paymentsURL)
			if err != nil {
				restFailureCount++
				restLastErr = err
				continue
			}
			resp.Body.Close()
			restSuccessCount++
		}

		for i := 0; i < countAmountCallsPerIteration; i++ {
			resp, err := httpClient.Get(countAmountURL)
			if err != nil {
				countAmountFailureCount++
				countAmountLastErr = err
				continue
			}
			resp.Body.Close()
			countAmountSuccessCount++
		}

		select {
		case <-restLogTicker.C:
			fields := map[string]any{"success": restSuccessCount, "failure": restFailureCount}
			if restLastErr != nil {
				fields["last_err"] = restLastErr.Error()
			}
			logging.Info("worker", fmt.Sprintf("GET /payments_slow stats success=%d failure=%d", restSuccessCount, restFailureCount), fields)
			restSuccessCount, restFailureCount = 0, 0
			restLastErr = nil

			countAmountFields := map[string]any{"success": countAmountSuccessCount, "failure": countAmountFailureCount}
			if countAmountLastErr != nil {
				countAmountFields["last_err"] = countAmountLastErr.Error()
			}
			logging.Info("worker", fmt.Sprintf("GET /count_amount stats success=%d failure=%d", countAmountSuccessCount, countAmountFailureCount), countAmountFields)
			countAmountSuccessCount, countAmountFailureCount = 0, 0
			countAmountLastErr = nil
		default:
		}

		time.Sleep(time.Duration(sleepMs) * time.Millisecond)
	}
}

func runReconcile(cfg *config.Config) {
	logging.Info("reconcile", "Starting reconciliation mode", nil)

	db := mustInitDB(cfg)
	defer func() {
		logging.Info("database", "Closing database connection", nil)
		_ = db.Close()
	}()

	paymentRepo := repository.NewPaymentRepository(db)

	if !cfg.Spanner.Enabled {
		logging.FatalWithDetails("reconcile", "Spanner must be enabled for reconciliation", "", nil)
	}

	spannerService, err := service.NewSpannerService(context.Background(), &cfg.Spanner)
	if err != nil {
		logging.FatalWithDetails("reconcile", "Failed to initialize Spanner service", err.Error(), nil)
	}
	defer func() {
		_ = spannerService.Close()
	}()

	if err := spannerService.TestConnection(context.Background()); err != nil {
		logging.FatalWithDetails("reconcile", "Spanner connection test failed", err.Error(), nil)
	}

	result, err := service.RunReconciliation(context.Background(), paymentRepo, spannerService)
	if err != nil {
		logging.FatalWithDetails("reconcile", "Reconciliation failed", err.Error(), nil)
	}

	logging.Info("reconcile", "Reconciliation completed", map[string]any{
		"total":              result.TotalPayments,
		"matched":            result.Matched,
		"mismatched":         result.Mismatched,
		"missing_in_spanner": result.MissingInSpanner,
	})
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

	const maxAttempts = 6
	const retryInterval = 10 * time.Second

	for attempt := 1; attempt <= maxAttempts; attempt++ {
		logging.Info("database", fmt.Sprintf("Attempting database connection %d/%d", attempt, maxAttempts), nil)

		ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		err = db.PingContext(ctx)
		cancel()

		if err == nil {
			logging.Info("database", "Database connection established successfully", nil)
			return db
		}

		logging.ErrorWithDetails("database", "Failed to connect to database, retrying", err.Error(), map[string]any{
			"attempt":      attempt,
			"max_attempts": maxAttempts,
			"retry_in":     retryInterval.String(),
		})

		if attempt == maxAttempts {
			logging.FatalWithDetails("database", "Failed to connect to database after all attempts", err.Error(), nil)
		}

		time.Sleep(retryInterval)
	}

	return db
}
