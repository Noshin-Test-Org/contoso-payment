#!/bin/bash

# Database Failure Alert Test
echo "🔥 Database Failure Alert Test"
echo "=============================="

APP_URL="http://localhost:8080"

# Cleanup function to ensure proxy is scaled back up on exit
cleanup() {
    echo ""
    echo "🧹 Cleanup: Ensuring CloudSQL Proxy is scaled back up..."
    gcloud sql instances patch rca-e2e-staging-db-d140 --activation-policy=ALWAYS --quiet >/dev/null 2>&1
}

# Set up cleanup on script exit
trap cleanup EXIT

get_metrics() {
    FAILURES=$(curl -s $APP_URL/metrics | grep 'payment_failures_total [0-9]' | awk '{print $2}')
    echo "Payment Failures: $FAILURES"
}

echo "📊 Initial State:"
get_metrics

echo ""
echo "🔽 Step 1: Scaling down CloudSQL Proxy to simulate database failure..."
kubectl scale deployment cloud-sql-proxy --replicas=0 -n rca-e2e

echo "⏰ Waiting for database to be unavailable..."
sleep 15

echo ""
echo "🚨 Step 2: Making payment requests (these will fail at database level)..."

# Make valid payment requests that will fail due to DB being down
for i in {1..4}; do
    echo "🚨 Payment Request $i (DB unavailable):"
    curl -s -X POST $APP_URL/make-payment \
        -H "Content-Type: application/json" \
        -d '{"amount": 1000, "currency": "USD", "description": "Test DB failure"}' | jq .
    echo "   $(get_metrics)"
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

read -p "📋 Ready to restore database? (y/N): " restore_confirm
if [[ $restore_confirm == [yY] ]]; then
    echo ""
    echo "🔼 Starting CloudSQL database instance..."
    gcloud sql instances patch rca-e2e-staging-db-d140 --activation-policy=ALWAYS --quiet
    echo "✅ Database restore initiated!"
else
    echo "⏸️  Database remains down - restore manually when ready"
fi

echo "🎯 Test Complete!"
