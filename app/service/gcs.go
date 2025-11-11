package service

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"cloud.google.com/go/storage"
	"google.golang.org/api/option"

	"github.com/xfabric-sec/terraform-rca-e2e/app/common"
	"github.com/xfabric-sec/terraform-rca-e2e/app/config"
	"github.com/xfabric-sec/terraform-rca-e2e/app/logging"
)

// GCSService handles Google Cloud Storage operations
type GCSService struct {
	client *storage.Client
	config *config.GCSConfig
}

// NewGCSService creates a new GCS service
func NewGCSService(ctx context.Context, cfg *config.GCSConfig) (*GCSService, error) {
	var client *storage.Client
	var err error

	if cfg.CredentialsFile != "" {
		client, err = storage.NewClient(ctx, option.WithCredentialsFile(cfg.CredentialsFile))
	} else {
		// Use default credentials (works in GCP environments)
		client, err = storage.NewClient(ctx)
	}

	if err != nil {
		return nil, fmt.Errorf("failed to create GCS client: %w", err)
	}

	return &GCSService{
		client: client,
		config: cfg,
	}, nil
}

// SavePaymentResponse saves payment processing response to GCS and returns the file reference
func (s *GCSService) SavePaymentResponse(ctx context.Context, payment *common.Payment) (string, error) {
	// Create payment response data
	responseData := map[string]any{
		"payment_id":         payment.ID,
		"amount":             payment.Amount,
		"currency":           payment.Currency,
		"status":             payment.Status,
		"processor_response": payment.ProcessorResponse,
		"metadata":           payment.Metadata,
		"created_at":         payment.CreatedAt,
		"updated_at":         payment.UpdatedAt,
		"saved_at":           time.Now(),
	}

	// Marshal to JSON
	jsonData, err := json.MarshalIndent(responseData, "", "  ")
	if err != nil {
		return "", common.NewInternalError("failed to marshal payment response", err.Error())
	}

	// Generate object name
	objectName := s.generateObjectName(payment)

	// Get bucket handle
	bucket := s.client.Bucket(s.config.BucketName)

	// Create object writer
	obj := bucket.Object(objectName)
	writer := obj.NewWriter(ctx)

	// Set object attributes
	writer.ContentType = "application/json"
	writer.Metadata = map[string]string{
		"payment_id": fmt.Sprintf("%d", payment.ID),
		"status":     string(payment.Status),
		"currency":   payment.Currency,
		"created_by": "payment-service",
	}

	// Write data
	if _, err := writer.Write(jsonData); err != nil {
		_ = writer.Close()
		return "", common.NewInternalError("failed to write to GCS", err.Error())
	}

	// Close writer
	if err := writer.Close(); err != nil {
		return "", common.NewInternalError("failed to close GCS writer", err.Error())
	}

	// Generate the full GCS path for database storage
	gcsReference := fmt.Sprintf("gs://%s/%s", s.config.BucketName, objectName)

	logging.Info("gcs", "Successfully saved payment response to GCS", map[string]any{
		"gcs_reference": gcsReference,
		"bucket":        s.config.BucketName,
		"object_name":   objectName,
	})
	return gcsReference, nil
}

// Close closes the GCS client
func (s *GCSService) Close() error {
	if s.client != nil {
		return s.client.Close()
	}
	return nil
}

// generateObjectName generates a unique object name for a payment
func (s *GCSService) generateObjectName(payment *common.Payment) string {
	timestamp := payment.CreatedAt.Format("2006/01/02")
	return fmt.Sprintf("%s/%s/payment_%d_%s.json",
		s.config.PaymentResponsePath,
		timestamp,
		payment.ID,
		string(payment.Status),
	)
}

// TestConnection tests the GCS connection
func (s *GCSService) TestConnection(ctx context.Context) error {
	// Try to get bucket attributes
	bucket := s.client.Bucket(s.config.BucketName)
	_, err := bucket.Attrs(ctx)

	if err != nil {
		return fmt.Errorf("GCS connection test failed: %w", err)
	}

	logging.Info("gcs", "GCS connection test successful", map[string]any{
		"bucket": s.config.BucketName,
	})
	return nil
}
