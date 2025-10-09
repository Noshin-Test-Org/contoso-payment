package service

import (
	"context"
	"encoding/json"
	"fmt"
	"log"
	"time"

	"github.com/example/rca-e2e-app/domain"
	"github.com/example/rca-e2e-app/metrics"
	"github.com/example/rca-e2e-app/repository"
)

// PaymentService handles payment business logic
type PaymentService struct {
	repo      *repository.PaymentRepository
	processor *PaymentProcessor
	gcs       *GCSService
}

// NewPaymentService creates a new payment service
func NewPaymentService(repo *repository.PaymentRepository, processor *PaymentProcessor, gcs *GCSService) *PaymentService {
	return &PaymentService{
		repo:      repo,
		processor: processor,
		gcs:       gcs,
	}
}

// ProcessPayment processes a payment request
func (s *PaymentService) ProcessPayment(ctx context.Context, req *domain.PaymentRequest) (*domain.PaymentResponse, error) {
	// Validate request
	if err := req.IsValid(); err != nil {
		return nil, err
	}

	// Create payment record
	payment := req.ToPayment()

	// Store initial payment record
	if err := s.repo.Create(payment); err != nil {
		// Mark payment as failed due to database issue
		payment.Status = domain.PaymentStatusError
		payment.ProcessorResponse = map[string]interface{}{
			"error":   "Database unavailable - payment could not be stored",
			"details": err.Error(),
		}

		// Record payment failure metrics even when DB is down
		metrics.RecordPayment(string(payment.Status))

		s.logPaymentEvent("ERROR", fmt.Sprintf("Payment failed - database unavailable: %v", err), payment)

		// Return a payment response indicating failure rather than a system error
		return &domain.PaymentResponse{
			ID:       0, // No ID since it wasn't created
			Amount:   payment.Amount,
			Currency: payment.Currency,
			Status:   payment.Status,
			Message:  "Payment failed",
		}, nil
	}

	s.logPaymentEvent("INFO", "Payment record created", payment)

	// Prepare processor request
	processorReq := &domain.ProcessorRequest{
		Amount:      payment.Amount,
		Currency:    payment.Currency,
		Description: fmt.Sprintf("Payment %d", payment.ID),
		Metadata:    payment.Metadata,
	}

	// Call payment processor
	processorResp, err := s.processor.ProcessPayment(ctx, processorReq)

	// Update payment with processor response
	payment.ProcessorResponse = make(map[string]interface{})
	payment.UpdatedAt = time.Now()

	if err != nil {
		// Processor error - mark as error
		payment.Status = domain.PaymentStatusError
		if processorResp != nil {
			respJSON, _ := json.Marshal(processorResp)
			_ = json.Unmarshal(respJSON, &payment.ProcessorResponse)
		}
		payment.ProcessorResponse["error"] = err.Error()

		s.logPaymentEvent("ERROR", fmt.Sprintf("Processor error: %v", err), payment)
	} else {
		// Processor success - update status based on response
		respJSON, _ := json.Marshal(processorResp)
		_ = json.Unmarshal(respJSON, &payment.ProcessorResponse)

		switch processorResp.Status {
		case "success":
			payment.Status = domain.PaymentStatusSuccess
			s.logPaymentEvent("INFO", "Payment processed successfully", payment)
		case "failed":
			payment.Status = domain.PaymentStatusFailed
			s.logPaymentEvent("WARN", fmt.Sprintf("Payment failed: %s", processorResp.Message), payment)
		default:
			payment.Status = domain.PaymentStatusError
			s.logPaymentEvent("ERROR", fmt.Sprintf("Unknown processor status: %s", processorResp.Status), payment)
		}
	}

	// Update payment record
	if updateErr := s.repo.Update(payment); updateErr != nil {
		s.logPaymentEvent("ERROR", fmt.Sprintf("Failed to update payment record: %v", updateErr), payment)
		// Don't return the update error, as the payment was processed
	}

	// Save payment response to GCS (asynchronously to not block the response)
	if s.gcs != nil {
		go func() {
			gcsCtx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
			defer cancel()

			gcsFileRef, gcsErr := s.gcs.SavePaymentResponse(gcsCtx, payment)
			if gcsErr != nil {
				s.logPaymentEvent("ERROR", fmt.Sprintf("Failed to save payment response to GCS: %v", gcsErr), payment)
			} else {
				// Update payment record with GCS file reference
				payment.GCSFileReference = gcsFileRef
				if updateErr := s.repo.Update(payment); updateErr != nil {
					s.logPaymentEvent("ERROR", fmt.Sprintf("Failed to update payment with GCS reference: %v", updateErr), payment)
				} else {
					s.logPaymentEvent("INFO", fmt.Sprintf("Payment response saved to GCS: %s", gcsFileRef), payment)
				}
			}
		}()
	}

	// Record payment metrics
	metrics.RecordPayment(string(payment.Status))

	// Prepare response
	response := &domain.PaymentResponse{
		ID:       payment.ID,
		Amount:   payment.Amount,
		Currency: payment.Currency,
		Status:   payment.Status,
	}

	if payment.Status == domain.PaymentStatusSuccess {
		response.Message = "Payment processed successfully"
	} else if payment.Status == domain.PaymentStatusFailed && processorResp != nil {
		response.Message = processorResp.Message
	} else if err != nil {
		response.Message = "Payment processing failed"
	}

	return response, nil
}

// GetPayment retrieves a payment by ID
func (s *PaymentService) GetPayment(ctx context.Context, id int64) (*domain.Payment, error) {
	return s.repo.GetByID(id)
}

// ListPayments retrieves payments with pagination from database only
func (s *PaymentService) ListPayments(ctx context.Context, limit, offset int) ([]*domain.Payment, error) {
	if limit <= 0 || limit > 100 {
		limit = 20 // Default limit
	}

	if offset < 0 {
		offset = 0
	}

	return s.repo.List(limit, offset)
}

// logPaymentEvent logs payment-related events in structured format
func (s *PaymentService) logPaymentEvent(severity, message string, payment *domain.Payment) {
	logEvent := map[string]interface{}{
		"timestamp":  time.Now().Format("2006-01-02T15:04:05.000000"),
		"severity":   severity,
		"service":    "payment-service",
		"message":    message,
		"payment_id": payment.ID,
		"amount":     payment.Amount,
		"currency":   payment.Currency,
		"status":     payment.Status,
	}

	logJSON, _ := json.Marshal(logEvent)
	log.Println(string(logJSON))
}
