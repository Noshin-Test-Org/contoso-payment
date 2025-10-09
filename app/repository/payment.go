package repository

import (
	"database/sql"
	"encoding/json"
	"time"

	"github.com/example/rca-e2e-app/domain"
	"github.com/lib/pq"
)

// PaymentRepository handles payment database operations
type PaymentRepository struct {
	db *sql.DB
}

// NewPaymentRepository creates a new payment repository
func NewPaymentRepository(db *sql.DB) *PaymentRepository {
	return &PaymentRepository{db: db}
}

// Create inserts a new payment record
func (r *PaymentRepository) Create(payment *domain.Payment) error {
	query := `
		INSERT INTO payments (amount, currency, status, processor_response, metadata, gcs_file_reference, created_at, updated_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
		RETURNING id`

	processorResponseJSON, err := json.Marshal(payment.ProcessorResponse)
	if err != nil {
		return domain.NewDatabaseError("failed to marshal processor response", err.Error())
	}

	metadataJSON, err := json.Marshal(payment.Metadata)
	if err != nil {
		return domain.NewDatabaseError("failed to marshal metadata", err.Error())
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
		if pqErr, ok := err.(*pq.Error); ok {
			return domain.NewDatabaseError("failed to create payment", pqErr.Message)
		}
		return domain.NewDatabaseError("failed to create payment", err.Error())
	}

	return nil
}

// GetByID retrieves a payment by ID
func (r *PaymentRepository) GetByID(id int64) (*domain.Payment, error) {
	query := `
		SELECT id, amount, currency, status, processor_response, metadata, gcs_file_reference, created_at, updated_at
		FROM payments
		WHERE id = $1`

	var payment domain.Payment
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
		if err == sql.ErrNoRows {
			return nil, domain.NewNotFoundError("payment")
		}
		return nil, domain.NewDatabaseError("failed to get payment", err.Error())
	}

	if gcsFileReference.Valid {
		payment.GCSFileReference = gcsFileReference.String
	}

	if len(processorResponseJSON) > 0 {
		if err := json.Unmarshal(processorResponseJSON, &payment.ProcessorResponse); err != nil {
			return nil, domain.NewDatabaseError("failed to unmarshal processor response", err.Error())
		}
	}

	if len(metadataJSON) > 0 {
		if err := json.Unmarshal(metadataJSON, &payment.Metadata); err != nil {
			return nil, domain.NewDatabaseError("failed to unmarshal metadata", err.Error())
		}
	}

	return &payment, nil
}

// Update updates a payment record
func (r *PaymentRepository) Update(payment *domain.Payment) error {
	query := `
		UPDATE payments
		SET status = $2, processor_response = $3, metadata = $4, gcs_file_reference = $5, updated_at = $6
		WHERE id = $1`

	processorResponseJSON, err := json.Marshal(payment.ProcessorResponse)
	if err != nil {
		return domain.NewDatabaseError("failed to marshal processor response", err.Error())
	}

	metadataJSON, err := json.Marshal(payment.Metadata)
	if err != nil {
		return domain.NewDatabaseError("failed to marshal metadata", err.Error())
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
		if pqErr, ok := err.(*pq.Error); ok {
			return domain.NewDatabaseError("failed to update payment", pqErr.Message)
		}
		return domain.NewDatabaseError("failed to update payment", err.Error())
	}

	rowsAffected, err := result.RowsAffected()
	if err != nil {
		return domain.NewDatabaseError("failed to get rows affected", err.Error())
	}

	if rowsAffected == 0 {
		return domain.NewNotFoundError("payment")
	}

	return nil
}

// List retrieves payments with pagination
func (r *PaymentRepository) List(limit, offset int) ([]*domain.Payment, error) {
	query := `
		SELECT id, amount, currency, status, processor_response, metadata, gcs_file_reference, created_at, updated_at
		FROM payments
		ORDER BY created_at DESC
		LIMIT $1 OFFSET $2`

	rows, err := r.db.Query(query, limit, offset)
	if err != nil {
		return nil, domain.NewDatabaseError("failed to list payments", err.Error())
	}
	defer rows.Close()

	var payments []*domain.Payment

	for rows.Next() {
		var payment domain.Payment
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
			return nil, domain.NewDatabaseError("failed to scan payment", err.Error())
		}

		if gcsFileReference.Valid {
			payment.GCSFileReference = gcsFileReference.String
		}

		if len(processorResponseJSON) > 0 {
			if err := json.Unmarshal(processorResponseJSON, &payment.ProcessorResponse); err != nil {
				return nil, domain.NewDatabaseError("failed to unmarshal processor response", err.Error())
			}
		}

		if len(metadataJSON) > 0 {
			if err := json.Unmarshal(metadataJSON, &payment.Metadata); err != nil {
				return nil, domain.NewDatabaseError("failed to unmarshal metadata", err.Error())
			}
		}

		payments = append(payments, &payment)
	}

	if err := rows.Err(); err != nil {
		return nil, domain.NewDatabaseError("failed to iterate payments", err.Error())
	}

	return payments, nil
}
