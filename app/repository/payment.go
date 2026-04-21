package repository

import (
	"database/sql"
	"encoding/json"
	"errors"
	"time"

	"github.com/lib/pq"
	"contoso-payment/common"
)

// PaymentRepository handles payment database operations
type PaymentRepository struct {
	db *sql.DB
}

// NewPaymentRepository creates a new payment repository
func NewPaymentRepository(db *sql.DB) *PaymentRepository {
	return &PaymentRepository{db: db}
}

// marshalJSON marshals payment JSON fields and returns the JSON bytes
func (r *PaymentRepository) marshalJSON(processorResponse, metadata map[string]any) ([]byte, []byte, error) {
	processorResponseJSON, err := json.Marshal(processorResponse)
	if err != nil {
		return nil, nil, common.NewDatabaseError("failed to marshal processor response", err.Error())
	}

	metadataJSON, err := json.Marshal(metadata)
	if err != nil {
		return nil, nil, common.NewDatabaseError("failed to marshal metadata", err.Error())
	}

	return processorResponseJSON, metadataJSON, nil
}

// unmarshalJSON unmarshals JSON fields into payment struct
func (r *PaymentRepository) unmarshalJSON(payment *common.Payment, processorResponseJSON, metadataJSON []byte) error {
	if len(processorResponseJSON) > 0 {
		if err := json.Unmarshal(processorResponseJSON, &payment.ProcessorResponse); err != nil {
			return common.NewDatabaseError("failed to unmarshal processor response", err.Error())
		}
	}

	if len(metadataJSON) > 0 {
		if err := json.Unmarshal(metadataJSON, &payment.Metadata); err != nil {
			return common.NewDatabaseError("failed to unmarshal metadata", err.Error())
		}
	}

	return nil
}

// setGCSFileReference sets the GCS file reference if valid
func (r *PaymentRepository) setGCSFileReference(payment *common.Payment, gcsFileReference sql.NullString) {
	if gcsFileReference.Valid {
		payment.GCSFileReference = gcsFileReference.String
	}
}

// Create inserts a new payment record
func (r *PaymentRepository) Create(payment *common.Payment) error {
	query := `
		INSERT INTO payments (amount, currency, status, processor_response, metadata, gcs_file_reference, created_at, updated_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
		RETURNING id`

	processorResponseJSON, metadataJSON, err := r.marshalJSON(payment.ProcessorResponse, payment.Metadata)
	if err != nil {
		return err
	}

	err = r.db.QueryRow(
		query,
		payment.Amount,
		payment.Currency,
		payment.Status,
		processorResponseJSON,
		metadataJSON,
		payment.GCSFileReference,
		payment.CreatedAt,
		payment.UpdatedAt,
	).Scan(&payment.ID)

	if err != nil {
		var pqErr *pq.Error
		if errors.As(err, &pqErr) {
			return common.NewDatabaseError("failed to create payment", pqErr.Message)
		}
		return common.NewDatabaseError("failed to create payment", err.Error())
	}

	return nil
}

// GetByID retrieves a payment by ID
func (r *PaymentRepository) GetByID(id int64) (*common.Payment, error) {
	query := `
		SELECT id, amount, currency, status, processor_response, metadata, gcs_file_reference, created_at, updated_at
		FROM payments
		WHERE id = $1`

	var payment common.Payment
	var processorResponseJSON, metadataJSON []byte
	var gcsFileReference sql.NullString

	err := r.db.QueryRow(query, id).Scan(
		&payment.ID,
		&payment.Amount,
		&payment.Currency,
		&payment.Status,
		&processorResponseJSON,
		&metadataJSON,
		&gcsFileReference,
		&payment.CreatedAt,
		&payment.UpdatedAt,
	)

	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, common.NewNotFoundError("payment")
		}
		return nil, common.NewDatabaseError("failed to get payment", err.Error())
	}

	r.setGCSFileReference(&payment, gcsFileReference)

	if err := r.unmarshalJSON(&payment, processorResponseJSON, metadataJSON); err != nil {
		return nil, err
	}

	return &payment, nil
}

// Update updates a payment record
func (r *PaymentRepository) Update(payment *common.Payment) error {
	query := `
		UPDATE payments
		SET status = $2, processor_response = $3, metadata = $4, gcs_file_reference = $5, updated_at = $6
		WHERE id = $1`

	processorResponseJSON, metadataJSON, err := r.marshalJSON(payment.ProcessorResponse, payment.Metadata)
	if err != nil {
		return err
	}

	payment.UpdatedAt = time.Now()

	result, err := r.db.Exec(
		query,
		payment.ID,
		payment.Status,
		processorResponseJSON,
		metadataJSON,
		payment.GCSFileReference,
		payment.UpdatedAt,
	)

	if err != nil {
		var pqErr *pq.Error
		if errors.As(err, &pqErr) {
			return common.NewDatabaseError("failed to update payment", pqErr.Message)
		}
		return common.NewDatabaseError("failed to update payment", err.Error())
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return common.NewDatabaseError("failed to get rows affected", err.Error())
	}

	if rowsAffected == 0 {
		return common.NewNotFoundError("payment")
	}

	return nil
}

// List retrieves payments with pagination
func (r *PaymentRepository) List(limit, offset int) ([]*common.Payment, error) {
	query := `
		SELECT id, amount, currency, status, processor_response, metadata, gcs_file_reference, created_at, updated_at
		FROM payments
		ORDER BY created_at DESC
		LIMIT $1 OFFSET $2`

	rows, err := r.db.Query(query, limit, offset)
	if err != nil {
		return nil, common.NewDatabaseError("failed to list payments", err.Error())
	}
	defer func(rows *sql.Rows) {
		_ = rows.Close()
	}(rows)

	var payments []*common.Payment

	for rows.Next() {
		var payment common.Payment
		var processorResponseJSON, metadataJSON []byte
		var gcsFileReference sql.NullString

		err := rows.Scan(
			&payment.ID,
			&payment.Amount,
			&payment.Currency,
			&payment.Status,
			&processorResponseJSON,
			&metadataJSON,
			&gcsFileReference,
			&payment.CreatedAt,
			&payment.UpdatedAt,
		)

		if err != nil {
			return nil, common.NewDatabaseError("failed to scan payment", err.Error())
		}

		r.setGCSFileReference(&payment, gcsFileReference)

		if err := r.unmarshalJSON(&payment, processorResponseJSON, metadataJSON); err != nil {
			return nil, err
		}

		payments = append(payments, &payment)
	}

	if err := rows.Err(); err != nil {
		return nil, common.NewDatabaseError("failed to iterate payments", err.Error())
	}

	return payments, nil
}

// ListAll retrieves all payments ordered by id, used for batch reconciliation
// ListSlow runs inside a transaction with pg_sleep to simulate a slow query for connection pool saturation testing
func (r *PaymentRepository) ListSlow(limit, offset int, sleepInMs int) ([]*common.Payment, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, common.NewDatabaseError("failed to begin transaction", err.Error())
	}
	defer func() { _ = tx.Rollback() }()

	if _, err := tx.Exec("SELECT pg_sleep($1)", float64(sleepInMs)/1000.0); err != nil {
		return nil, common.NewDatabaseError("pg_sleep failed", err.Error())
	}

	query := `
		SELECT id, amount, currency, status, processor_response, metadata, gcs_file_reference, created_at, updated_at
		FROM payments
		ORDER BY id ASC
		LIMIT $1 OFFSET $2`

	rows, err := tx.Query(query, limit, offset)
	if err != nil {
		return nil, common.NewDatabaseError("failed to list payments (slow)", err.Error())
	}
	defer func() { _ = rows.Close() }()

	var payments []*common.Payment
	for rows.Next() {
		var payment common.Payment
		var processorResponseJSON, metadataJSON []byte
		var gcsFileReference sql.NullString

		err := rows.Scan(
			&payment.ID, &payment.Amount, &payment.Currency, &payment.Status,
			&processorResponseJSON, &metadataJSON, &gcsFileReference,
			&payment.CreatedAt, &payment.UpdatedAt,
		)
		if err != nil {
			return nil, common.NewDatabaseError("failed to scan payment", err.Error())
		}

		r.setGCSFileReference(&payment, gcsFileReference)

		if err := r.unmarshalJSON(&payment, processorResponseJSON, metadataJSON); err != nil {
			return nil, err
		}

		payments = append(payments, &payment)
	}

	if err := rows.Err(); err != nil {
		return nil, common.NewDatabaseError("failed to iterate payments", err.Error())
	}

	if err := tx.Commit(); err != nil {
		return nil, common.NewDatabaseError("failed to commit transaction", err.Error())
	}

	return payments, nil
}

func (r *PaymentRepository) ListAll() ([]*common.Payment, error) {
	query := `
		SELECT id, amount, currency, status, processor_response, metadata, gcs_file_reference, created_at, updated_at
		FROM payments
		ORDER BY id ASC`

	rows, err := r.db.Query(query)
	if err != nil {
		return nil, common.NewDatabaseError("failed to list all payments", err.Error())
	}
	defer func(rows *sql.Rows) {
		_ = rows.Close()
	}(rows)

	var payments []*common.Payment

	for rows.Next() {
		var payment common.Payment
		var processorResponseJSON, metadataJSON []byte
		var gcsFileReference sql.NullString

		err := rows.Scan(
			&payment.ID,
			&payment.Amount,
			&payment.Currency,
			&payment.Status,
			&processorResponseJSON,
			&metadataJSON,
			&gcsFileReference,
			&payment.CreatedAt,
			&payment.UpdatedAt,
		)

		if err != nil {
			return nil, common.NewDatabaseError("failed to scan payment", err.Error())
		}

		r.setGCSFileReference(&payment, gcsFileReference)

		if err := r.unmarshalJSON(&payment, processorResponseJSON, metadataJSON); err != nil {
			return nil, err
		}

		payments = append(payments, &payment)
	}

	if err := rows.Err(); err != nil {
		return nil, common.NewDatabaseError("failed to iterate payments", err.Error())
	}

	return payments, nil
}
