package common

import (
	"time"
)

// PaymentStatus represents the status of a payment
type PaymentStatus string

const (
	PaymentStatusPending PaymentStatus = "pending"
	PaymentStatusSuccess PaymentStatus = "success"
	PaymentStatusFailed  PaymentStatus = "failed"
	PaymentStatusError   PaymentStatus = "error"
)

// Payment represents a payment record
type Payment struct {
	ID                int64          `json:"id" db:"id"`
	Amount            int64          `json:"amount" db:"amount"` // Amount in cents
	Currency          string         `json:"currency" db:"currency"`
	Status            PaymentStatus  `json:"status" db:"status"`
	ProcessorResponse map[string]any `json:"processor_response" db:"processor_response"`
	Metadata          map[string]any `json:"metadata" db:"metadata"`
	GCSFileReference  string         `json:"gcs_file_reference,omitempty" db:"gcs_file_reference"`
	CreatedAt         time.Time      `json:"created_at" db:"created_at"`
	UpdatedAt         time.Time      `json:"updated_at" db:"updated_at"`
}

// PaymentRequest represents a payment request
type PaymentRequest struct {
	Amount      int64          `json:"amount" validate:"required,min=1"`
	Currency    string         `json:"currency" validate:"required,len=3"`
	Description string         `json:"description,omitempty"`
	Metadata    map[string]any `json:"metadata,omitempty"`
}

// PaymentResponse represents a payment response
type PaymentResponse struct {
	ID       int64         `json:"id"`
	Amount   int64         `json:"amount"`
	Currency string        `json:"currency"`
	Status   PaymentStatus `json:"status"`
	Message  string        `json:"message,omitempty"`
}

// ProcessorRequest represents a request to the payment processor
type ProcessorRequest struct {
	Amount      int64          `json:"amount"`
	Currency    string         `json:"currency"`
	Description string         `json:"description,omitempty"`
	Metadata    map[string]any `json:"metadata,omitempty"`
}

// ProcessorResponse represents a response from the payment processor
type ProcessorResponse struct {
	TransactionID string         `json:"transaction_id"`
	Status        string         `json:"status"`
	Message       string         `json:"message"`
	Data          map[string]any `json:"data,omitempty"`
}

// VerificationResult represents the result of cross-store payment verification
type VerificationResult struct {
	PaymentID     int64  `json:"payment_id"`
	Verified      bool   `json:"verified"`
	PostgresFound bool   `json:"postgres_found"`
	SpannerFound  bool   `json:"spanner_found"`
	AmountMatch   bool   `json:"amount_match,omitempty"`
	CurrencyMatch bool   `json:"currency_match,omitempty"`
	StatusMatch   bool   `json:"status_match,omitempty"`
	Message       string `json:"message"`
}

// IsValid checks if the payment request is valid
func (pr *PaymentRequest) IsValid() error {
	if pr.Amount <= 0 {
		return NewValidationError("amount must be greater than 0")
	}
	if len(pr.Currency) != 3 {
		return NewValidationError("currency must be a 3-character code")
	}
	return nil
}

// ToPayment converts a PaymentRequest to a Payment entity
func (pr *PaymentRequest) ToPayment() *Payment {
	now := time.Now()
	return &Payment{
		Amount:    pr.Amount,
		Currency:  pr.Currency,
		Status:    PaymentStatusPending,
		Metadata:  pr.Metadata,
		CreatedAt: now,
		UpdatedAt: now,
	}
}
