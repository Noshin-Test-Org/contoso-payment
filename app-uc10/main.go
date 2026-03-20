package main

import (
	"context"
	"database/sql"
	"fmt"
	"log"
	"net/http"
	"os"
	"strconv"
	"time"

	_ "github.com/lib/pq"
)

var (
	db          *sql.DB
	serviceName string
)

func main() {
	serviceName = getEnv("SERVICE_NAME", "uc10-service")
	poolSize := getEnvInt("DB_POOL_SIZE", 0)
	port := getEnv("PORT", "8080")

	dsn := fmt.Sprintf(
		"host=%s port=%s user=%s password=%s dbname=%s sslmode=%s",
		getEnv("DB_HOST", "127.0.0.1"),
		getEnv("DB_PORT", "5432"),
		getEnv("DB_USER", ""),
		getEnv("DB_PASSWORD", ""),
		getEnv("DB_NAME", "appdb"),
		getEnv("DB_SSLMODE", "disable"),
	)

	var err error
	db, err = sql.Open("postgres", dsn)
	if err != nil {
		log.Fatalf("[%s] failed to open database: %v", serviceName, err)
	}
	defer db.Close()

	if poolSize > 0 {
		db.SetMaxOpenConns(poolSize)
		log.Printf("[%s] DB_POOL_SIZE=%d (max open connections per pod)", serviceName, poolSize)
	} else {
		log.Printf("[%s] DB_POOL_SIZE not set, using unlimited connections", serviceName)
	}

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := db.PingContext(ctx); err != nil {
		log.Fatalf("[%s] database ping failed: %v", serviceName, err)
	}
	log.Printf("[%s] database connection established", serviceName)

	mux := http.NewServeMux()

	mux.HandleFunc("/healthz", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		fmt.Fprintf(w, `{"status":"ok","service":"%s"}`, serviceName)
	})

	// /query opens a real DB connection from the pool on every call
	mux.HandleFunc("/query", func(w http.ResponseWriter, r *http.Request) {
		var result int
		if err := db.QueryRowContext(r.Context(), "SELECT 1").Scan(&result); err != nil {
			log.Printf("[%s] query failed: %v", serviceName, err)
			w.Header().Set("Content-Type", "application/json")
			http.Error(w, fmt.Sprintf(`{"error":"%s","service":"%s"}`, err.Error(), serviceName), http.StatusInternalServerError)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		fmt.Fprintf(w, `{"result":%d,"service":"%s"}`, result, serviceName)
	})

	log.Printf("[%s] listening on :%s", serviceName, port)
	if err := http.ListenAndServe(":"+port, mux); err != nil {
		log.Fatalf("[%s] server failed: %v", serviceName, err)
	}
}

func getEnv(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

func getEnvInt(key string, fallback int) int {
	if v := os.Getenv(key); v != "" {
		if i, err := strconv.Atoi(v); err == nil {
			return i
		}
	}
	return fallback
}
