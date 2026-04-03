#!/bin/bash

APP_NAME="contoso-payment"

APP_URL="http://localhost:8200"
PROMETHEUS_URL="http://localhost:9100"
ALERTMANAGER_URL="http://localhost:9200"

CLUSTER_NAME="${APP_NAME}-staging-cluster"
CLUSTER_ZONE="us-central1-a"

APP_NAMESPACE="${APP_NAME}"
MONITORING_NAMESPACE="monitoring"

APP_SERVICE="${APP_NAME}-staging-app"
PROMETHEUS_SERVICE="prometheus-stack-kube-prom-prometheus"
ALERTMANAGER_SERVICE="prometheus-stack-kube-prom-alertmanager"

APP_LOCAL_PORT=8200
PROMETHEUS_LOCAL_PORT=9100
ALERTMANAGER_LOCAL_PORT=9200
APP_PORT="${APP_LOCAL_PORT}:80"
PROMETHEUS_PORT="${PROMETHEUS_LOCAL_PORT}:9090"
ALERTMANAGER_PORT="${ALERTMANAGER_LOCAL_PORT}:9093"

DB_INSTANCE="${APP_NAME}-staging-db-d140"
RESTORE_PROMPTED=false

for arg in "$@"; do
    case "$arg" in
        --help|-h)
            echo "Usage: $0"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg"
            echo "Use --help for usage."
            exit 1
            ;;
    esac
done

prompt_restore_db() {
    if [[ "$RESTORE_PROMPTED" == "true" ]]; then
        return 0
    fi
    RESTORE_PROMPTED=true
    local status
    local state
    status=$(gcloud sql instances describe "$DB_INSTANCE" --format="value(settings.activationPolicy)" 2>/dev/null)
    state=$(gcloud sql instances describe "$DB_INSTANCE" --format="value(state)" 2>/dev/null)
    if [[ "$status" != "NEVER" || "$state" != "STOPPED" ]]; then
        return 0
    fi
    read -rp "📋 Restore/start CloudSQL instance '$DB_INSTANCE'? (y/N): " restore_confirm
    if [[ $restore_confirm == [yY] ]]; then
        echo ""
        echo "🔼 Starting CloudSQL database instance..."
        gcloud sql instances patch "$DB_INSTANCE" --activation-policy=ALWAYS --quiet
        echo "✅ Database restore initiated!"
    else
        echo ""
        echo "⏸️  Database remains down"
        echo "⚠️  Remember to restore manually:"
        echo "   gcloud sql instances patch $DB_INSTANCE --activation-policy=ALWAYS"
    fi
}

# Cleanup function to ensure database is started on exit
PORT_FORWARD_PIDS=()
cleanup() {
    for pid in "${PORT_FORWARD_PIDS[@]}"; do
        kill "$pid" >/dev/null 2>&1 || true
    done
    prompt_restore_db
}

# Set up cleanup on script exit
trap cleanup EXIT

get_metrics() {
    metrics=$(curl -sf "${APP_URL}/metrics" || true)
    if [[ -z "$metrics" ]]; then
        echo "❌ Aborting: app is not responding"
        return 1
    fi

    FAILURES=$(echo "$metrics" | grep 'payment_failures_total [0-9]' | awk '{print $2}')
    echo "Payment Failures: $FAILURES"
}

ensure_command() {
    local cmd="$1"
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "❌ Missing required command: $cmd"
        exit 1
    fi
}

ensure_gcloud_auth() {
    if gcloud auth list --filter=status:ACTIVE --format="value(account)" | grep -q .; then
        return 0
    fi
    echo "🔐 No active gcloud account found. Starting login..."
    gcloud auth login
    if ! gcloud auth list --filter=status:ACTIVE --format="value(account)" | grep -q .; then
        echo "❌ gcloud authentication failed"
        exit 1
    fi
}

get_cluster_credentials() {
    echo "🔑 Getting cluster credentials..."
    gcloud container clusters get-credentials "$CLUSTER_NAME" --zone="$CLUSTER_ZONE"
}

is_port_listening() {
    local port="$1"
    if command -v lsof >/dev/null 2>&1; then
        lsof -iTCP:"$port" -sTCP:LISTEN >/dev/null 2>&1
        return $?
    fi
    return 1
}

start_port_forward() {
    local namespace="$1"
    local service="$2"
    local mapping="$3"
    local port_label="$4"
    local local_port="${mapping%%:*}"

    if is_port_listening "$local_port"; then
        echo "✅ Port $local_port already in use - skipping $port_label port-forward"
        return 0
    fi

    echo "➡️  Port-forwarding $port_label on $local_port..."
    kubectl port-forward -n "$namespace" "svc/$service" "$mapping" >/tmp/port-forward-"$local_port".log 2>&1 &
    PORT_FORWARD_PIDS+=("$!")

    for i in {1..10}; do
        if is_port_listening "$local_port"; then
            echo "✅ $port_label port-forward ready"
            return 0
        fi
        sleep 1
    done

    echo "⚠️  $port_label port-forward may not be ready yet"
    return 0
}

setup_prereqs() {
    echo "🔧 Checking prerequisites..."
    ensure_command gcloud
    ensure_command kubectl
    ensure_command jq
    ensure_command curl

    ensure_gcloud_auth
    get_cluster_credentials

    echo "🌐 Setting up port-forwards..."
    if is_port_listening "$APP_LOCAL_PORT"; then
        echo "❌ Port $APP_LOCAL_PORT is already in use (App)"
        exit 1
    fi
    if is_port_listening "$PROMETHEUS_LOCAL_PORT"; then
        echo "❌ Port $PROMETHEUS_LOCAL_PORT is already in use (Prometheus)"
        exit 1
    fi
    if is_port_listening "$ALERTMANAGER_LOCAL_PORT"; then
        echo "❌ Port $ALERTMANAGER_LOCAL_PORT is already in use (AlertManager)"
        exit 1
    fi

    start_port_forward "$APP_NAMESPACE" "$APP_SERVICE" "$APP_PORT" "App"
    start_port_forward "$MONITORING_NAMESPACE" "$PROMETHEUS_SERVICE" "$PROMETHEUS_PORT" "Prometheus"
    start_port_forward "$MONITORING_NAMESPACE" "$ALERTMANAGER_SERVICE" "$ALERTMANAGER_PORT" "AlertManager"
}

echo "🔥 Database Failure Alert Test"
setup_prereqs

# Function to check if database instance is stopped
check_db_stopped() {
    local status
    local state
    status=$(gcloud sql instances describe "$DB_INSTANCE" --format="value(settings.activationPolicy)" 2>/dev/null)
    state=$(gcloud sql instances describe "$DB_INSTANCE" --format="value(state)" 2>/dev/null)
    
    if [[ "$status" == "NEVER" && "$state" == "STOPPED" ]]; then
        return 0  # Database is stopped
    else
        return 1  # Database is not stopped
    fi
}

# Function to wait for database to be fully stopped
wait_for_db_stopped() {
    echo "🔍 Verifying database instance is fully stopped..."
    for i in {1..20}; do
        if check_db_stopped; then
            echo "✅ Database instance confirmed stopped"
            return 0
        fi
        echo "   Waiting for database to stop... (attempt $i/20)"
        sleep 10
    done
    echo "⚠️  Timeout waiting for database to be fully stopped"
    return 1
}


echo "📊 Initial State:"
if ! initial_metrics=$(get_metrics); then
    exit 1
fi
echo "$initial_metrics"

echo ""
echo "🔍 Step 1: Checking database status..."
if check_db_stopped; then
    echo "✅ Database is already stopped - proceeding directly to payment requests"
else
    read -rp "⚠️  Stop CloudSQL instance '$DB_INSTANCE' now? (y/N): " stop_confirm
    if [[ $stop_confirm != [yY] ]]; then
        echo "❌ Aborting: database stop canceled"
        exit 1
    fi

    echo "🔽 Database is running - stopping CloudSQL database instance to simulate database failure..."
    gcloud sql instances patch "$DB_INSTANCE" --activation-policy=NEVER --quiet
    
    echo "⏰ Waiting 60 seconds for database to be fully stopped..."
    sleep 60
    
    # Verify database is stopped before proceeding
    echo "🔍 Verifying database is fully stopped before testing..."
    if ! wait_for_db_stopped; then
        echo "❌ Database instance may not be fully stopped, but proceeding with test..."
    else
        echo "✅ Database confirmed stopped - ready for payment failure test"
    fi
fi

run_payment_requests() {
    echo ""
    echo "🚨 Step 2: Making payment requests (these will fail at database level)..."

    # Make valid payment requests that will fail due to DB being down
    for i in {1..4}; do
        echo "🚨 Payment Request $i (DB unavailable):"
        curl -s -X POST $APP_URL/make-payment \
            -H "Content-Type: application/json" \
            -d '{"amount": 1000, "currency": "USD", "description": "Test DB failure"}' | jq .
        echo "   Metrics: $(get_metrics)"
        sleep 2
    done

    echo ""
    echo "📈 Final Failure Metrics:"
    get_metrics

    echo ""
    echo "🔍 Check Alerts:"
    echo "   Prometheus: $PROMETHEUS_URL/alerts"
    echo "   AlertManager: $ALERTMANAGER_URL/#/alerts"
    echo ""
    echo "💡 Alert should trigger if >2 failures occurred"
    echo ""
}

while true; do
    run_payment_requests

    read -rp "Choose: [t]rigger again, [e]nd: " action
    case "$action" in
        t|T)
            echo ""
            echo "🔁 Triggering alert again..."
            ;;
        e|E)
            break
            ;;
        *)
            echo "Invalid choice. Please choose t or e."
            ;;
    esac
done

echo ""
prompt_restore_db
echo "🎯 Test Complete!"
