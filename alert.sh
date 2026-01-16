#!/bin/bash
APP_URL="http://localhost:8080"

for arg in "$@"; do
    case "$arg" in
        --no-restore|-n)
            RESTORE_ON_EXIT=false
            ;;
        --help|-h)
            echo "Usage: $0 [--no-restore|-n]"
            echo "  --no-restore, -n   Exit without restoring the database"
            exit 0
            ;;
        *)
            echo "Unknown option: $arg"
            echo "Use --help for usage."
            exit 1
            ;;
    esac
done

echo "🔥 Database Failure Alert Test"

# Cleanup function to ensure database is started on exit
RESTORE_ON_EXIT=true
cleanup() {
    if [[ "$RESTORE_ON_EXIT" != "true" ]]; then
        return 0
    fi
    echo ""
    echo "🧹 Cleanup: Ensuring database is started..."
    gcloud sql instances patch rca-e2e-staging-db-d140 --activation-policy=ALWAYS --quiet >/dev/null 2>&1
}

# Set up cleanup on script exit
trap cleanup EXIT

get_metrics() {
    FAILURES=$(curl -s $APP_URL/metrics | grep 'payment_failures_total [0-9]' | awk '{print $2}')
    echo "Payment Failures: $FAILURES"
}

# Function to check if database instance is stopped
check_db_stopped() {
    local status
    local state
    status=$(gcloud sql instances describe rca-e2e-staging-db-d140 --format="value(settings.activationPolicy)" 2>/dev/null)
    state=$(gcloud sql instances describe rca-e2e-staging-db-d140 --format="value(state)" 2>/dev/null)
    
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
get_metrics

echo ""
echo "🔍 Step 1: Checking database status..."
if check_db_stopped; then
    echo "✅ Database is already stopped - proceeding directly to payment requests"
else
    echo "🔽 Database is running - stopping CloudSQL database instance to simulate database failure..."
    gcloud sql instances patch rca-e2e-staging-db-d140 --activation-policy=NEVER --quiet
    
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
    echo "   Prometheus: http://localhost:9090/alerts"
    echo "   AlertManager: http://localhost:9093/#/alerts"
    echo ""
    echo "💡 Alert should trigger if >2 failures occurred"
    echo ""
}

while true; do
    run_payment_requests

    read -rp "Choose: [r]estore & exit, e[x]it without restore, [t]rigger again: " action
    case "$action" in
        r|R)
            echo ""
            echo "🔼 Step 3: Starting CloudSQL database instance..."
            gcloud sql instances patch rca-e2e-staging-db-d140 --activation-policy=ALWAYS --quiet
            
            echo "⏰ Waiting for database to start..."
            sleep 60
            echo "✅ Database restore initiated!"
            break
            ;;
        x|X)
            RESTORE_ON_EXIT=false
            echo ""
            echo "⏸️  Database remains down"
            echo "⚠️  Remember to restore manually:"
            echo "   gcloud sql instances patch rca-e2e-staging-db-d140 --activation-policy=ALWAYS"
            break
            ;;
        t|T)
            echo ""
            echo "🔁 Triggering alert again..."
            ;;
        *)
            echo "Invalid choice. Please choose r, x, or t."
            ;;
    esac
done

echo ""
echo "🎯 Test Complete!"