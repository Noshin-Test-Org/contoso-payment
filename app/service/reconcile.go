package service

import (
	"context"
	"fmt"

	"contoso-payment/logging"
	"contoso-payment/repository"
)

// ReconciliationResult holds the outcome of a batch reconciliation run
type ReconciliationResult struct {
	TotalPayments    int
	Matched          int
	Mismatched       int
	MissingInSpanner int
}

// RunReconciliation performs a batch comparison of all payments in Postgres against Spanner.
// It returns an error only on infrastructure failure (e.g. cannot connect to Postgres).
// Mismatches are logged but do not cause an error return.
func RunReconciliation(ctx context.Context, repo *repository.PaymentRepository, spanner *SpannerService) (*ReconciliationResult, error) {
	payments, err := repo.ListAll()
	if err != nil {
		return nil, fmt.Errorf("failed to list payments from Postgres: %w", err)
	}

	result := &ReconciliationResult{TotalPayments: len(payments)}

	logging.Info("reconcile", "Starting batch reconciliation", map[string]any{
		"total_payments": result.TotalPayments,
	})

	for _, pgPayment := range payments {
		paymentID := fmt.Sprintf("%d", pgPayment.ID)
		spannerPayment, err := spanner.GetPayment(ctx, paymentID)
		if err != nil {
			result.MissingInSpanner++
			logging.Warn("reconcile", "Payment missing from Spanner", map[string]any{
				"payment_id": pgPayment.ID,
				"error":      err.Error(),
			})
			continue
		}

		amountMatch := pgPayment.Amount == spannerPayment.Amount
		currencyMatch := pgPayment.Currency == spannerPayment.Currency
		statusMatch := string(pgPayment.Status) == spannerPayment.Status

		if amountMatch && currencyMatch && statusMatch {
			result.Matched++
		} else {
			result.Mismatched++
			mismatches := []string{}
			if !amountMatch {
				mismatches = append(mismatches, fmt.Sprintf("amount(pg=%d,spanner=%d)", pgPayment.Amount, spannerPayment.Amount))
			}
			if !currencyMatch {
				mismatches = append(mismatches, fmt.Sprintf("currency(pg=%s,spanner=%s)", pgPayment.Currency, spannerPayment.Currency))
			}
			if !statusMatch {
				mismatches = append(mismatches, fmt.Sprintf("status(pg=%s,spanner=%s)", pgPayment.Status, spannerPayment.Status))
			}
			logging.Warn("reconcile", "Payment mismatch detected", map[string]any{
				"payment_id": pgPayment.ID,
				"mismatches": mismatches,
			})
		}
	}

	logging.Info("reconcile", "Batch reconciliation complete", map[string]any{
		"total":              result.TotalPayments,
		"matched":            result.Matched,
		"mismatched":         result.Mismatched,
		"missing_in_spanner": result.MissingInSpanner,
	})

	return result, nil
}
