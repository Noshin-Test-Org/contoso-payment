package service

import (
	"context"
	"encoding/json"
	"fmt"
	"strings"
	"time"

	"contoso-payment/common"
	"contoso-payment/logging"
	"contoso-payment/metrics"
	"contoso-payment/repository"
)

// PaymentService handles payment business logic
type PaymentService struct {
	repo        *repository.PaymentRepository
	processor   *PaymentProcessor
	gcs         *GCSService
	azureBlob   *AzureBlobService
	pubsub      *PubSubService
	bigtable    *BigtableService
	spanner     *SpannerService
	kms         *KMSService
	sardine        *SardineService
	serviceName    string
	blockThreshold float64
}

// NewPaymentService creates a new payment service
func NewPaymentService(repo *repository.PaymentRepository, processor *PaymentProcessor, gcs *GCSService, azureBlob *AzureBlobService, pubsub *PubSubService, bigtable *BigtableService, spanner *SpannerService, kms *KMSService, sardine *SardineService, serviceName string, blockThreshold float64) *PaymentService {
	return &PaymentService{
		repo:           repo,
		processor:      processor,
		gcs:            gcs,
		azureBlob:      azureBlob,
		pubsub:         pubsub,
		bigtable:       bigtable,
		spanner:        spanner,
		kms:            kms,
		sardine:        sardine,
		serviceName:    serviceName,
		blockThreshold: blockThreshold,
	}
}

// ProcessPayment processes a payment request
func (s *PaymentService) ProcessPayment(ctx context.Context, req *common.PaymentRequest) (*common.PaymentResponse, error) {
	// Validate request
	if err := req.IsValid(); err != nil {
		return nil, err
	}

	// Run fraud screening before processing
	if s.sardine != nil {
		fraudReq := &FraudCheckRequest{
			Amount:      req.Amount,
			Currency:    req.Currency,
			PaymentType: "card",
		}
		if req.Metadata != nil {
			if email, ok := req.Metadata["email"].(string); ok {
				fraudReq.Email = email
			}
			if customerID, ok := req.Metadata["customer_id"].(string); ok {
				fraudReq.CustomerID = customerID
			}
			if ip, ok := req.Metadata["ip_address"].(string); ok {
				fraudReq.IPAddress = ip
			}
		}

		fraudResp, fraudErr := s.sardine.CheckTransactionRisk(ctx, fraudReq)
		if fraudErr != nil {
			logging.WarnWithDetails("sardine", "Fraud check failed, proceeding with payment", fraudErr.Error(), map[string]any{
				"amount":   req.Amount,
				"currency": req.Currency,
			})
		} else if fraudResp.Action == "block" || fraudResp.Score >= s.blockThreshold {
			logging.Warn("sardine", "Payment blocked by fraud detection", map[string]any{
				"risk_level": fraudResp.RiskLevel,
				"score":      fraudResp.Score,
				"signals":    fraudResp.Signals,
				"request_id": fraudResp.RequestID,
			})
			return nil, &common.Error{
				Type:    common.ErrorTypeValidation,
				Message: "Payment declined by risk assessment",
				Details: fmt.Sprintf("risk_level=%s score=%.1f", fraudResp.RiskLevel, fraudResp.Score),
			}
		}
	}

	// Create payment record
	payment := req.ToPayment()

	// Store initial payment record
	if err := s.repo.Create(payment); err != nil {
		// Mark payment as failed due to database issue
		payment.Status = common.PaymentStatusError
		payment.ProcessorResponse = map[string]any{
			"error":   "Database unavailable - payment could not be stored",
			"details": err.Error(),
		}

		// Record payment failure metrics even when DB is down
		metrics.RecordPaymentFailure()

		logging.ErrorWithDetails("payment", "Payment failed - database unavailable", err.Error(), map[string]any{
			"payment_id": payment.ID,
			"status":     payment.Status,
			"amount":     payment.Amount,
			"currency":   payment.Currency,
		})

		// Return a payment response indicating failure rather than a system error
		return &common.PaymentResponse{
			ID:       0, // No ID since it wasn't created
			Amount:   payment.Amount,
			Currency: payment.Currency,
			Status:   payment.Status,
			Message:  "Payment failed",
		}, nil
	}

	logging.Info("payment", "Payment record created", map[string]any{
		"payment_id": payment.ID,
		"amount":     payment.Amount,
		"currency":   payment.Currency,
	})

	// Encrypt sensitive metadata if KMS is available
	if s.kms != nil && payment.Metadata != nil {
		go func() {
			kmsCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
			defer cancel()

			// Define sensitive fields to encrypt
			sensitiveFields := map[string]interface{}{}
			for key, value := range payment.Metadata {
				// Encrypt customer_id, card_token, or any field containing "token", "card", "ssn", "secret"
				if key == "customer_id" || key == "card_token" ||
					contains(key, []string{"token", "card", "ssn", "secret", "password"}) {
					sensitiveFields[key] = value
				}
			}

			if len(sensitiveFields) > 0 {
				encrypted, err := s.kms.EncryptSensitiveData(kmsCtx, sensitiveFields)
				if err != nil {
					logging.WarnWithDetails("kms", "Failed to encrypt sensitive metadata", err.Error(), map[string]any{
						"payment_id":  payment.ID,
						"field_count": len(sensitiveFields),
					})
				} else {
					logging.Info("kms", "Sensitive metadata encrypted", map[string]any{
						"payment_id":  payment.ID,
						"field_count": len(encrypted),
					})
				}
			}
		}()
	}

	// Prepare processor request
	processorReq := &common.ProcessorRequest{
		Amount:      payment.Amount,
		Currency:    payment.Currency,
		Description: fmt.Sprintf("Payment %d", payment.ID),
		Metadata:    payment.Metadata,
	}

	// Call payment processor
	processorResp, err := s.processor.ProcessPayment(ctx, processorReq)

	// Update payment with processor response
	payment.ProcessorResponse = make(map[string]any)
	payment.UpdatedAt = time.Now()

	if err != nil {
		// Processor error - mark as error
		payment.Status = common.PaymentStatusError
		if processorResp != nil {
			respJSON, _ := json.Marshal(processorResp)
			_ = json.Unmarshal(respJSON, &payment.ProcessorResponse)
		}
		payment.ProcessorResponse["error"] = err.Error()

		logging.ErrorWithDetails("processor", "Payment processor error", err.Error(), map[string]any{
			"payment_id": payment.ID,
			"amount":     payment.Amount,
			"currency":   payment.Currency,
		})
	} else {
		// Processor success - update status based on response
		respJSON, _ := json.Marshal(processorResp)
		_ = json.Unmarshal(respJSON, &payment.ProcessorResponse)

		switch processorResp.Status {
		case "success":
			payment.Status = common.PaymentStatusSuccess
			logging.Info("payment", "Payment processed successfully", map[string]any{
				"payment_id": payment.ID,
				"status":     payment.Status,
				"amount":     payment.Amount,
				"currency":   payment.Currency,
			})
		case "failed":
			payment.Status = common.PaymentStatusFailed
			logging.Warn("payment", "Payment failed by processor", map[string]any{
				"payment_id":        payment.ID,
				"status":            payment.Status,
				"amount":            payment.Amount,
				"currency":          payment.Currency,
				"processor_message": processorResp.Message,
			})
		default:
			payment.Status = common.PaymentStatusError
			logging.Error("processor", "Unknown processor status", map[string]any{
				"payment_id":       payment.ID,
				"amount":           payment.Amount,
				"currency":         payment.Currency,
				"processor_status": processorResp.Status,
			})
		}
	}

	// Update payment record
	if updateErr := s.repo.Update(payment); updateErr != nil {
		logging.ErrorWithDetails("database", "Failed to update payment record", updateErr.Error(), map[string]any{
			"payment_id": payment.ID,
			"status":     payment.Status,
		})
		// Don't return the update error, as the payment was processed
	}

	// Save payment response to GCS (asynchronously to not block the response)
	if s.gcs != nil {
		go func() {
			gcsCtx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
			defer cancel()

			gcsFileRef, gcsErr := s.gcs.SavePaymentResponse(gcsCtx, payment)
			if gcsErr != nil {
				logging.WarnWithDetails("gcs", "Failed to save payment response to GCS", gcsErr.Error(), map[string]any{
					"payment_id": payment.ID,
				})
				metrics.RecordGCSUploadFailure()
			} else {
				// Update payment record with GCS file reference
				payment.GCSFileReference = gcsFileRef
				if updateErr := s.repo.Update(payment); updateErr != nil {
					logging.ErrorWithDetails("database", "Failed to update payment with GCS reference", updateErr.Error(), map[string]any{
						"payment_id":         payment.ID,
						"gcs_file_reference": gcsFileRef,
					})
				} else {
					logging.Info("gcs", "Payment response saved to GCS", map[string]any{
						"payment_id":         payment.ID,
						"gcs_file_reference": gcsFileRef,
					})
				}
			}
		}()
	}

	// Save payment response to Azure Blob Storage (asynchronously to not block the response)
	if s.azureBlob != nil {
		go func() {
			azureCtx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
			defer cancel()

			azureFileRef, azureErr := s.azureBlob.SavePaymentResponse(azureCtx, payment)
			if azureErr != nil {
				logging.WarnWithDetails("azure_blob", "Failed to save payment response to Azure Blob Storage", azureErr.Error(), map[string]any{
					"payment_id": payment.ID,
				})
				metrics.RecordAzureBlobUploadFailure()
			} else {
				logging.Info("azure_blob", "Payment response saved to Azure Blob Storage", map[string]any{
					"payment_id":           payment.ID,
					"azure_file_reference": azureFileRef,
				})
			}
		}()
	}

	// Publish the payment response to Pub/Sub (asynchronously to not block the response)
	if s.pubsub != nil {
		go func() {
			pubsubCtx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
			defer cancel()

			if pubsubErr := s.pubsub.PublishPaymentResponse(pubsubCtx, payment); pubsubErr != nil {
				logging.WarnWithDetails("pubsub", "Failed to publish payment response to Pub/Sub", pubsubErr.Error(), map[string]any{
					"payment_id": payment.ID,
					"status":     payment.Status,
				})
			} else {
				logging.Info("pubsub", "Payment response published to Pub/Sub", map[string]any{
					"payment_id": payment.ID,
					"status":     payment.Status,
					"amount":     payment.Amount,
					"currency":   payment.Currency,
				})
			}
		}()
	}

	// Write payment event to Bigtable (asynchronously to not block the response)
	if s.bigtable != nil {
		go func() {
			btCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
			defer cancel()

			err := s.bigtable.WritePaymentEvent(
				btCtx,
				payment.ID,
				string(payment.Status),
				float64(payment.Amount),
				payment.Currency,
			)
			if err != nil {
				logging.WarnWithDetails("bigtable", "Failed to write payment event", err.Error(), map[string]any{
					"payment_id": payment.ID,
					"status":     payment.Status,
				})
			} else {
				logging.Info("bigtable", "Payment event written to Bigtable", map[string]any{
					"payment_id": payment.ID,
					"status":     payment.Status,
					"amount":     payment.Amount,
					"currency":   payment.Currency,
				})
			}
		}()
	}

	// Write payment record to Spanner (asynchronously to not block the response)
	if s.spanner != nil {
		go func() {
			spannerCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
			defer cancel()

			err := s.spanner.CreatePayment(
				spannerCtx,
				fmt.Sprintf("%d", payment.ID), // Convert int64 ID to string for Spanner
				payment.Amount,
				payment.Currency,
				string(payment.Status),
			)
			if err != nil {
				logging.WarnWithDetails("spanner", "Failed to create payment in Spanner", err.Error(), map[string]any{
					"payment_id": payment.ID,
					"status":     payment.Status,
				})
			} else {
				logging.Info("spanner", "Payment created in Spanner", map[string]any{
					"payment_id": payment.ID,
					"status":     payment.Status,
					"amount":     payment.Amount,
					"currency":   payment.Currency,
				})
			}
		}()
	}

	// Record payment failure metrics if payment failed
	if payment.Status == common.PaymentStatusError || payment.Status == common.PaymentStatusFailed {
		metrics.RecordPaymentFailure()
	}

	// Prepare response
	response := &common.PaymentResponse{
		ID:       payment.ID,
		Amount:   payment.Amount,
		Currency: payment.Currency,
		Status:   payment.Status,
	}

	if payment.Status == common.PaymentStatusSuccess {
		response.Message = "Payment processed successfully"
	} else if payment.Status == common.PaymentStatusFailed && processorResp != nil {
		response.Message = processorResp.Message
	} else if err != nil {
		response.Message = "Payment processing failed"
	}

	return response, nil
}

// GetPayment retrieves a payment by ID
func (s *PaymentService) GetPayment(id int64) (*common.Payment, error) {
	return s.repo.GetByID(id)
}

// ListPayments retrieves payments with pagination from database only
func (s *PaymentService) ListPayments(limit, offset int) ([]*common.Payment, error) {
	if limit <= 0 || limit > 100 {
		limit = 20 // Default limit
	}

	if offset < 0 {
		offset = 0
	}

	return s.repo.List(limit, offset)
}

// ListPaymentsSlow runs a slow query inside a transaction using pg_sleep for connection pool saturation testing
func (s *PaymentService) ListPaymentsSlow(limit, offset int, sleepInMs int) ([]*common.Payment, error) {
	if limit <= 0 || limit > 100 {
		limit = 20
	}
	if offset < 0 {
		offset = 0
	}
	if sleepInMs <= 0 {
		sleepInMs = 1000
	}
	return s.repo.ListSlow(limit, offset, sleepInMs)
}

func (s *PaymentService) CountAmount() (map[string]any, error) {
	return s.repo.CountAmount()
}

// VerifyPayment performs cross-store verification by comparing PostgreSQL and Spanner records
func (s *PaymentService) VerifyPayment(ctx context.Context, id int64) (*common.VerificationResult, error) {
	result := &common.VerificationResult{PaymentID: id}

	// Step 1: Read from PostgreSQL (primary store)
	pgPayment, err := s.repo.GetByID(id)
	if err != nil {
		result.PostgresFound = false
		result.Message = "Payment not found in primary store"
		return result, nil
	}
	result.PostgresFound = true

	// Step 2: Read from Spanner (distributed ledger)
	if s.spanner == nil {
		result.Message = "Spanner not configured, verification skipped"
		result.Verified = true
		return result, nil
	}

	spannerPayment, err := s.spanner.GetPayment(ctx, fmt.Sprintf("%d", id))
	if err != nil {
		result.SpannerFound = false
		result.Verified = false
		result.Message = "Payment not found in distributed ledger — possible data consistency issue"
		logging.Warn("verification", "Payment missing from Spanner", map[string]any{
			"payment_id": id,
			"error":      err.Error(),
		})
		return result, nil
	}
	result.SpannerFound = true

	// Step 3: Compare records across stores
	result.AmountMatch = pgPayment.Amount == spannerPayment.Amount
	result.CurrencyMatch = pgPayment.Currency == spannerPayment.Currency
	result.StatusMatch = string(pgPayment.Status) == spannerPayment.Status

	if result.AmountMatch && result.CurrencyMatch && result.StatusMatch {
		result.Verified = true
		result.Message = "Payment verified across all stores"
	} else {
		result.Verified = false
		mismatches := []string{}
		if !result.AmountMatch {
			mismatches = append(mismatches, fmt.Sprintf("amount (pg=%d, spanner=%d)", pgPayment.Amount, spannerPayment.Amount))
		}
		if !result.CurrencyMatch {
			mismatches = append(mismatches, fmt.Sprintf("currency (pg=%s, spanner=%s)", pgPayment.Currency, spannerPayment.Currency))
		}
		if !result.StatusMatch {
			mismatches = append(mismatches, fmt.Sprintf("status (pg=%s, spanner=%s)", pgPayment.Status, spannerPayment.Status))
		}
		result.Message = fmt.Sprintf("Data mismatch detected: %s", strings.Join(mismatches, ", "))
		logging.Warn("verification", "Cross-store mismatch detected", map[string]any{
			"payment_id": id,
			"mismatches": mismatches,
		})
	}

	return result, nil
}

// contains checks if a string contains any of the substrings (case-insensitive)
func contains(s string, substrs []string) bool {
	lower := strings.ToLower(s)
	for _, substr := range substrs {
		if strings.Contains(lower, strings.ToLower(substr)) {
			return true
		}
	}
	return false
}
