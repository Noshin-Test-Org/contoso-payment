package service

import (
	"context"
	"fmt"
	"time"

	"cloud.google.com/go/spanner"
	"github.com/xfabric-sec/terraform-rca-e2e/app/config"
	"github.com/xfabric-sec/terraform-rca-e2e/app/logging"
	"google.golang.org/api/iterator"
)

// SpannerService handles Cloud Spanner operations
type SpannerService struct {
	client       *spanner.Client
	projectID    string
	instanceName string
	databaseName string
}

// Payment represents a payment record in Spanner
type Payment struct {
	ID        string    `json:"id" spanner:"id"`
	Amount    int64     `json:"amount" spanner:"amount"`
	Currency  string    `json:"currency" spanner:"currency"`
	Status    string    `json:"status" spanner:"status"`
	CreatedAt time.Time `json:"created_at" spanner:"created_at"`
}

// NewSpannerService creates a new Spanner service
func NewSpannerService(ctx context.Context, cfg *config.SpannerConfig) (*SpannerService, error) {
	if !cfg.Enabled {
		return nil, fmt.Errorf("spanner is not enabled")
	}

	// Build the full database path: projects/{project}/instances/{instance}/databases/{database}
	databasePath := fmt.Sprintf("projects/%s/instances/%s/databases/%s",
		cfg.ProjectID, cfg.InstanceName, cfg.DatabaseName)

	// Create Spanner client
	client, err := spanner.NewClient(ctx, databasePath)
	if err != nil {
		return nil, fmt.Errorf("failed to create Spanner client: %w", err)
	}

	return &SpannerService{
		client:       client,
		projectID:    cfg.ProjectID,
		instanceName: cfg.InstanceName,
		databaseName: cfg.DatabaseName,
	}, nil
}

// TestConnection tests the Spanner connection by querying the database
func (s *SpannerService) TestConnection(ctx context.Context) error {
	// Try to execute a simple query to verify connection
	stmt := spanner.Statement{
		SQL: `SELECT 1 as test`,
	}

	iter := s.client.Single().Query(ctx, stmt)
	defer iter.Stop()

	_, err := iter.Next()
	if err != nil && err != iterator.Done {
		return fmt.Errorf("failed to test Spanner connection: %w", err)
	}

	logging.Info("spanner", "Spanner connection test successful", map[string]any{
		"instance_name": s.instanceName,
		"database_name": s.databaseName,
		"project_id":    s.projectID,
	})

	return nil
}

// CreatePayment inserts a new payment record into Spanner
func (s *SpannerService) CreatePayment(ctx context.Context, id string, amount int64, currency string, status string) error {
	mutation := spanner.InsertMap("payments", map[string]interface{}{
		"id":         id,
		"amount":     amount,
		"currency":   currency,
		"status":     status,
		"created_at": spanner.CommitTimestamp,
	})

	_, err := s.client.Apply(ctx, []*spanner.Mutation{mutation})
	if err != nil {
		return fmt.Errorf("failed to create payment in Spanner: %w", err)
	}

	logging.Info("spanner", "Payment created in Spanner", map[string]any{
		"payment_id": id,
		"amount":     amount,
		"currency":   currency,
		"status":     status,
	})

	return nil
}

// GetPayment retrieves a single payment by ID
func (s *SpannerService) GetPayment(ctx context.Context, paymentID string) (*Payment, error) {
	row, err := s.client.Single().ReadRow(ctx, "payments", spanner.Key{paymentID},
		[]string{"id", "amount", "currency", "status", "created_at"})
	if err != nil {
		return nil, fmt.Errorf("failed to get payment from Spanner: %w", err)
	}

	var payment Payment
	if err := row.ToStruct(&payment); err != nil {
		return nil, fmt.Errorf("failed to parse payment data: %w", err)
	}

	logging.Info("spanner", "Payment retrieved from Spanner", map[string]any{
		"payment_id": paymentID,
	})

	return &payment, nil
}

// QueryPayments retrieves multiple payments with optional filtering
func (s *SpannerService) QueryPayments(ctx context.Context, limit int64) ([]Payment, error) {
	stmt := spanner.Statement{
		SQL: `SELECT id, amount, currency, status, created_at 
		      FROM payments 
		      ORDER BY created_at DESC 
		      LIMIT @limit`,
		Params: map[string]interface{}{
			"limit": limit,
		},
	}

	iter := s.client.Single().Query(ctx, stmt)
	defer iter.Stop()

	var payments []Payment
	for {
		row, err := iter.Next()
		if err == iterator.Done {
			break
		}
		if err != nil {
			return nil, fmt.Errorf("failed to query payments: %w", err)
		}

		var payment Payment
		if err := row.ToStruct(&payment); err != nil {
			return nil, fmt.Errorf("failed to parse payment data: %w", err)
		}
		payments = append(payments, payment)
	}

	logging.Info("spanner", "Payments queried from Spanner", map[string]any{
		"payment_count": len(payments),
		"limit":         limit,
	})

	return payments, nil
}

// UpdatePaymentStatus updates the status of an existing payment
func (s *SpannerService) UpdatePaymentStatus(ctx context.Context, paymentID string, newStatus string) error {
	mutation := spanner.UpdateMap("payments", map[string]interface{}{
		"id":     paymentID,
		"status": newStatus,
	})

	_, err := s.client.Apply(ctx, []*spanner.Mutation{mutation})
	if err != nil {
		return fmt.Errorf("failed to update payment status in Spanner: %w", err)
	}

	logging.Info("spanner", "Payment status updated in Spanner", map[string]any{
		"payment_id": paymentID,
		"new_status": newStatus,
	})

	return nil
}

// DeletePayment deletes a payment by ID
func (s *SpannerService) DeletePayment(ctx context.Context, paymentID string) error {
	mutation := spanner.Delete("payments", spanner.Key{paymentID})

	_, err := s.client.Apply(ctx, []*spanner.Mutation{mutation})
	if err != nil {
		return fmt.Errorf("failed to delete payment from Spanner: %w", err)
	}

	logging.Info("spanner", "Payment deleted from Spanner", map[string]any{
		"payment_id": paymentID,
	})

	return nil
}

// QueryPaymentsByStatus retrieves payments filtered by status
func (s *SpannerService) QueryPaymentsByStatus(ctx context.Context, status string, limit int64) ([]Payment, error) {
	stmt := spanner.Statement{
		SQL: `SELECT id, amount, currency, status, created_at 
		      FROM payments@{FORCE_INDEX=idx_payments_status}
		      WHERE status = @status 
		      ORDER BY created_at DESC 
		      LIMIT @limit`,
		Params: map[string]interface{}{
			"status": status,
			"limit":  limit,
		},
	}

	iter := s.client.Single().Query(ctx, stmt)
	defer iter.Stop()

	var payments []Payment
	for {
		row, err := iter.Next()
		if err == iterator.Done {
			break
		}
		if err != nil {
			return nil, fmt.Errorf("failed to query payments by status: %w", err)
		}

		var payment Payment
		if err := row.ToStruct(&payment); err != nil {
			return nil, fmt.Errorf("failed to parse payment data: %w", err)
		}
		payments = append(payments, payment)
	}

	logging.Info("spanner", "Payments queried by status from Spanner", map[string]any{
		"status":        status,
		"payment_count": len(payments),
	})

	return payments, nil
}

// Close closes the Spanner client
func (s *SpannerService) Close() error {
	if s.client != nil {
		s.client.Close()
		logging.Info("spanner", "Spanner client closed", map[string]any{
			"instance_name": s.instanceName,
			"database_name": s.databaseName,
		})
	}
	return nil
}
