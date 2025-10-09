package main

import (
	"context"
	"database/sql"
	"fmt"
	"log"
	"net/http"
	"time"

	"github.com/go-chi/chi/v5"
	"github.com/go-chi/chi/v5/middleware"
	_ "github.com/lib/pq"
	"github.com/prometheus/client_golang/prometheus/promhttp"

	"github.com/example/rca-e2e-app/config"
	"github.com/example/rca-e2e-app/handler"
	"github.com/example/rca-e2e-app/metrics"
	"github.com/example/rca-e2e-app/repository"
	"github.com/example/rca-e2e-app/service"
)

func main() {
	// Load configuration
	cfg := config.Load()

	// Initialize metrics
	metrics.Init()

	// Initialize database
	db := mustInitDB(cfg)
	defer func() {
		if db != nil {
			_ = db.Close()
		}
	}()

	// Run database migrations
	if err := repository.RunMigrations(db); err != nil {
		log.Fatalf("failed to run migrations: %v", err)
	}

	// Initialize repositories
	paymentRepo := repository.NewPaymentRepository(db)

	// Initialize services
	processor := service.NewPaymentProcessor(&cfg.Payment)

	// Initialize GCS service (optional, gracefully handle errors)
	var gcsService *service.GCSService
	if cfg.GCS.BucketName != "" {
		var err error
		gcsService, err = service.NewGCSService(context.Background(), &cfg.GCS)
		if err != nil {
			log.Printf("WARNING: Failed to initialize GCS service: %v", err)
			log.Printf("Payment responses will not be saved to GCS")
		} else {
			// Test GCS connection
			if err := gcsService.TestConnection(context.Background()); err != nil {
				log.Printf("WARNING: GCS connection test failed: %v", err)
				log.Printf("Payment responses may not be saved correctly")
			}
		}
	} else {
		log.Printf("INFO: GCS bucket not configured, payment responses will not be saved to GCS")
	}

	paymentService := service.NewPaymentService(paymentRepo, processor, gcsService)

	// Ensure GCS client is closed on shutdown
	defer func() {
		if gcsService != nil {
			_ = gcsService.Close()
		}
	}()

	// Initialize handlers
	paymentHandler := handler.NewPaymentHandler(paymentService)

	// Setup router
	router := chi.NewRouter()

	// Middleware
	router.Use(middleware.Logger)
	router.Use(middleware.Recoverer)
	router.Use(middleware.Timeout(60 * time.Second))

	// Health check endpoint
	router.Get("/healthz", func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("ok"))
	})

	// Metrics endpoint
	router.Handle("/metrics", promhttp.Handler())

	// Payment endpoints
	router.Post("/make-payment", paymentHandler.MakePayment)
	router.Get("/payments/{id}", paymentHandler.GetPayment)
	router.Get("/payments", paymentHandler.ListPayments)
	router.Get("/payments/{id}/gcs-response", paymentHandler.GetPaymentResponseFromGCS)

	// Start database health checker
	go func() {
		for {
			checkDB(db)
			time.Sleep(15 * time.Second)
		}
	}()

	// Start server
	addr := ":" + cfg.Server.Port
	log.Printf("Payment service starting on %s", addr)
	if err := http.ListenAndServe(addr, router); err != nil {
		log.Fatalf("server error: %v", err)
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
		metrics.DBUp.Set(0)
		log.Printf("ERROR: Unable to open DB: %v", err)
		return nil
	}

	if err := db.Ping(); err != nil {
		metrics.DBUp.Set(0)
		log.Printf("ERROR: Unable to connect to DB: %v", err)
	} else {
		metrics.DBUp.Set(1)
		log.Printf("INFO: Connected to database")
	}

	return db
}

func checkDB(db *sql.DB) {
	if db == nil {
		metrics.DBUp.Set(0)
		return
	}

	if err := db.Ping(); err != nil {
		metrics.DBUp.Set(0)
		log.Printf("ERROR: DB ping failed: %v", err)
		return
	}

	metrics.DBUp.Set(1)
}
