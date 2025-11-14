#!/bin/bash
APP_URL="http://localhost:8080"

get_metrics() {
    FAILURES=$(curl -s $APP_URL/metrics | grep 'payment_failures_total [0-9]' | awk '{print $2}')
    echo "Payment Failures: $FAILURES"
}

echo "📊 Initial State:"
get_metrics

echo ""
for i in {1..4}; do
    echo "🪣 Payment Request $i:"
    curl -s -X POST $APP_URL/make-payment \
        -H "Content-Type: application/json" \
        -d "{\"amount\": 1000, \"currency\": \"USD\", \"description\": \"Test of payment request $i\"}" | 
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
echo "   Alert should trigger if >2 payment failures occurred"
echo ""
echo "🎯 Test Complete!"

