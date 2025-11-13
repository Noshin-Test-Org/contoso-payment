package service

import (
	"context"
	"fmt"
	"time"

	"cloud.google.com/go/bigtable"
	"github.com/xfabric-sec/terraform-rca-e2e/app/config"
	"github.com/xfabric-sec/terraform-rca-e2e/app/logging"
)

// BigtableService handles Bigtable operations
type BigtableService struct {
	client       *bigtable.Client
	adminClient  *bigtable.AdminClient
	projectID    string
	instanceName string
	tableName    string
}

// NewBigtableService creates a new Bigtable service
func NewBigtableService(ctx context.Context, cfg *config.BigtableConfig) (*BigtableService, error) {
	if !cfg.Enabled {
		return nil, fmt.Errorf("Bigtable is not enabled")
	}

	// Create Bigtable data client
	client, err := bigtable.NewClient(ctx, cfg.ProjectID, cfg.InstanceName)
	if err != nil {
		return nil, fmt.Errorf("failed to create Bigtable client: %w", err)
	}

	// Create Bigtable admin client
	adminClient, err := bigtable.NewAdminClient(ctx, cfg.ProjectID, cfg.InstanceName)
	if err != nil {
		client.Close()
		return nil, fmt.Errorf("failed to create Bigtable admin client: %w", err)
	}

	return &BigtableService{
		client:       client,
		adminClient:  adminClient,
		projectID:    cfg.ProjectID,
		instanceName: cfg.InstanceName,
		tableName:    cfg.TableName,
	}, nil
}

// TestConnection tests the Bigtable connection
func (bt *BigtableService) TestConnection(ctx context.Context) error {
	// Check if table exists
	tables, err := bt.adminClient.Tables(ctx)
	if err != nil {
		return fmt.Errorf("failed to list tables: %w", err)
	}

	tableExists := false
	for _, table := range tables {
		if table == bt.tableName {
			tableExists = true
			break
		}
	}

	if !tableExists {
		return fmt.Errorf("table %s does not exist in instance %s", bt.tableName, bt.instanceName)
	}

	logging.Info("bigtable", "Bigtable connection test successful", map[string]any{
		"instance_name": bt.instanceName,
		"table_name":    bt.tableName,
		"project_id":    bt.projectID,
	})

	return nil
}

// WritePaymentEvent writes a payment event to Bigtable
func (bt *BigtableService) WritePaymentEvent(ctx context.Context, paymentID int64, status string, amount float64, currency string) error {
	tbl := bt.client.Open(bt.tableName)

	// Row key: payment_id with timestamp for uniqueness
	rowKey := fmt.Sprintf("payment#%d#%d", paymentID, time.Now().UnixNano())

	// Create mutation
	timestamp := bigtable.Now()
	mut := bigtable.NewMutation()
	mut.Set("cf1", "payment_id", timestamp, []byte(fmt.Sprintf("%d", paymentID)))
	mut.Set("cf1", "status", timestamp, []byte(status))
	mut.Set("cf1", "amount", timestamp, []byte(fmt.Sprintf("%.2f", amount)))
	mut.Set("cf1", "currency", timestamp, []byte(currency))
	mut.Set("cf1", "created_at", timestamp, []byte(time.Now().Format(time.RFC3339)))

	// Apply mutation
	if err := tbl.Apply(ctx, rowKey, mut); err != nil {
		return fmt.Errorf("failed to write payment event to Bigtable: %w", err)
	}

	logging.Info("bigtable", "Payment event written to Bigtable", map[string]any{
		"payment_id": paymentID,
		"status":     status,
		"row_key":    rowKey,
	})

	return nil
}

// ReadPaymentEvents reads payment events from Bigtable for a given payment ID
func (bt *BigtableService) ReadPaymentEvents(ctx context.Context, paymentID int64) ([]map[string]string, error) {
	tbl := bt.client.Open(bt.tableName)

	// Row key prefix for this payment
	prefix := fmt.Sprintf("payment#%d#", paymentID)

	var events []map[string]string

	// Read rows with matching prefix
	err := tbl.ReadRows(ctx, bigtable.PrefixRange(prefix), func(row bigtable.Row) bool {
		event := make(map[string]string)
		event["row_key"] = row.Key()

		// Extract column values
		for _, family := range row {
			for _, col := range family {
				columnName := col.Column[len("cf1:"):]
				event[columnName] = string(col.Value)
			}
		}

		events = append(events, event)
		return true // Continue reading
	})

	if err != nil {
		return nil, fmt.Errorf("failed to read payment events from Bigtable: %w", err)
	}

	logging.Info("bigtable", "Payment events read from Bigtable", map[string]any{
		"payment_id":  paymentID,
		"event_count": len(events),
	})

	return events, nil
}

// Close closes the Bigtable clients
func (bt *BigtableService) Close() error {
	if bt.adminClient != nil {
		if err := bt.adminClient.Close(); err != nil {
			logging.Warn("bigtable", "Failed to close Bigtable admin client", map[string]any{
				"error": err.Error(),
			})
		}
	}

	if bt.client != nil {
		if err := bt.client.Close(); err != nil {
			logging.Warn("bigtable", "Failed to close Bigtable client", map[string]any{
				"error": err.Error(),
			})
			return err
		}
	}

	return nil
}
