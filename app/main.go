package main

import (
	"database/sql"
	"encoding/json"
	"fmt"
	"log"
	"net/http"
	"os"
	"time"

	"github.com/go-chi/chi/v5"
	_ "github.com/lib/pq"
	"github.com/prometheus/client_golang/prometheus"
	"github.com/prometheus/client_golang/prometheus/promhttp"
)

type LogEvent struct {
	LogID     string `json:"log_id"`
	Timestamp string `json:"timestamp"`
	PodName   string `json:"pod_name"`
	Namespace string `json:"namespace"`
	Service   string `json:"service"`
	Severity  string `json:"severity"`
	Message   string `json:"message"`
	Error     string `json:"error"`
}

var (
	metricDBUp = prometheus.NewGauge(prometheus.GaugeOpts{
		Name: "db_up",
		Help: "Database connectivity status: 1 up, 0 down",
	})
	metricDBConfigError = prometheus.NewCounter(prometheus.CounterOpts{
		Name: "db_config_error_total",
		Help: "Number of database configuration errors detected",
	})
)

func init() {
	prometheus.MustRegister(metricDBUp)
	prometheus.MustRegister(metricDBConfigError)
}

func main() {
	router := chi.NewRouter()

	router.Get("/healthz", func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("ok"))
	})
	router.Handle("/metrics", promhttp.Handler())

	db := mustInitDB()
	defer func() {
		if db != nil {
			_ = db.Close()
		}
	}()

	go func() {
		for {
			checkDB(db)
			time.Sleep(15 * time.Second)
		}
	}()

	router.Post("/simulate/db-config-error", func(w http.ResponseWriter, r *http.Request) {
		metricDBConfigError.Inc()
		logJSON("ERROR", "Simulated database configuration error", "invalid credentials or db name")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("simulated"))
	})

	router.Post("/simulate/db-down", func(w http.ResponseWriter, r *http.Request) {
		// Attempt to connect to an undoubtedly closed port to emulate down DB
		_ = tryConnectOnce("127.0.0.1", "65432", "postgres", "postgres", "postgres")
		logJSON("ERROR", "Simulated database down", "connection refused")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("simulated"))
	})

	addr := ":8080"
	if v := os.Getenv("PORT"); v != "" {
		addr = ":" + v
	}
	log.Printf("listening on %s", addr)
	if err := http.ListenAndServe(addr, router); err != nil {
		log.Fatalf("server error: %v", err)
	}
}

func mustInitDB() *sql.DB {
	host := getEnvDefault("DB_HOST", "127.0.0.1")
	port := getEnvDefault("DB_PORT", "5432")
	user := getEnvDefault("DB_USER", "postgres")
	password := os.Getenv("DB_PASSWORD")
	database := getEnvDefault("DB_NAME", "postgres")
	sslmode := getEnvDefault("DB_SSLMODE", "disable")

	dsn := fmt.Sprintf("host=%s port=%s user=%s password=%s dbname=%s sslmode=%s", host, port, user, password, database, sslmode)
	db, err := sql.Open("postgres", dsn)
	if err != nil {
		metricDBUp.Set(0)
		logJSON("ERROR", "Unable to open DB", err.Error())
		return nil
	}
	if err := db.Ping(); err != nil {
		metricDBUp.Set(0)
		logJSON("ERROR", "Unable to connect to DB", err.Error())
	} else {
		metricDBUp.Set(1)
		logJSON("INFO", "Connected to DB", "")
	}
	return db
}

func checkDB(db *sql.DB) {
	if db == nil {
		metricDBUp.Set(0)
		return
	}
	if err := db.Ping(); err != nil {
		metricDBUp.Set(0)
		logJSON("ERROR", "DB ping failed", err.Error())
		return
	}
	metricDBUp.Set(1)
}

func tryConnectOnce(host, port, user, password, database string) error {
	dsn := fmt.Sprintf("host=%s port=%s user=%s password=%s dbname=%s sslmode=disable", host, port, user, password, database)
	db, err := sql.Open("postgres", dsn)
	if err != nil {
		return err
	}
	defer db.Close()
	return db.Ping()
}

func logJSON(severity, message, errMsg string) {
	e := LogEvent{
		LogID:     generateUUIDLike(),
		Timestamp: time.Now().Format("2006-01-02T15:04:05.000000"),
		PodName:   os.Getenv("POD_NAME"),
		Namespace: os.Getenv("POD_NAMESPACE"),
		Service:   getEnvDefault("SERVICE_NAME", "rca-e2e-app"),
		Severity:  severity,
		Message:   message,
		Error:     errMsg,
	}
	b, _ := json.Marshal(e)
	fmt.Println(string(b))
}

func generateUUIDLike() string {
	return fmt.Sprintf("%d-%d", time.Now().UnixNano(), os.Getpid())
}

func getEnvDefault(k, def string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return def
}
