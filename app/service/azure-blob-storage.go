package service

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"time"

	"github.com/Azure/azure-sdk-for-go/sdk/azidentity"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob"
	"github.com/Azure/azure-sdk-for-go/sdk/storage/azblob/blob"

	"github.com/xfabric-sec/terraform-rca-e2e/app/common"
	"github.com/xfabric-sec/terraform-rca-e2e/app/config"
	"github.com/xfabric-sec/terraform-rca-e2e/app/logging"
)

// AzureBlobService handles Azure Blob Storage operations
type AzureBlobService struct {
	client *azblob.Client
	config *config.AzureBlobConfig
}

// NewAzureBlobService creates a new Azure Blob service using the connection string.
// The connection string contains all necessary authentication information.
func NewAzureBlobService(ctx context.Context, cfg *config.AzureBlobConfig) (*AzureBlobService, error) {
	if cfg.AccountName == "" {
		return nil, fmt.Errorf("azure storage account name is required")
	}

	if cfg.ContainerName == "" {
		return nil, fmt.Errorf("azure storage container name is required")
	}

	if cfg.TenantID == "" || cfg.ClientID == "" {
		return nil, fmt.Errorf("azure tenant ID and client ID are required")
	}

	// --- NEW PART: Client Assertion Credential ---
	cred, err := azidentity.NewClientAssertionCredential(
		cfg.TenantID,
		cfg.ClientID,
		func(ctx context.Context) (string, error) {
			// Retrieve Google OIDC token from GKE metadata server
			audience := cfg.Audience // e.g. "gke-azure-blob"
			tokenURL := "http://metadata/computeMetadata/v1/instance/service-accounts/default/identity"

			req, _ := http.NewRequest("GET", tokenURL, nil)
			q := req.URL.Query()
			q.Add("audience", audience)
			q.Add("format", "full")
			req.URL.RawQuery = q.Encode()
			req.Header.Add("Metadata-Flavor", "Google")

			resp, err := http.DefaultClient.Do(req)
			if err != nil {
				return "", err
			}
			defer resp.Body.Close()

			body, _ := io.ReadAll(resp.Body)
			return string(body), nil
		},
		nil,
	)
	if err != nil {
		return nil, fmt.Errorf("failed to create client assertion credential: %w", err)
	}

	// Build the blob client using AAD (not connection string)
	endpoint := fmt.Sprintf("https://%s.blob.core.windows.net/", cfg.AccountName)
	client, err := azblob.NewClient(endpoint, cred, nil)
	if err != nil {
		return nil, fmt.Errorf("failed to create azure blob client: %w", err)
	}

	return &AzureBlobService{
		client: client,
		config: cfg,
	}, nil
}

// SavePaymentResponse saves payment processing response to Azure Blob Storage and returns the file reference
func (s *AzureBlobService) SavePaymentResponse(ctx context.Context, payment *common.Payment) (string, error) {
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

	// Generate object/blob name
	blobName := s.generateBlobName(payment)

	// Upload the JSON data using the azblob.Client UploadBuffer method
	_, err = s.client.UploadBuffer(ctx, s.config.ContainerName, blobName, jsonData, nil)
	if err != nil {
		return "", common.NewInternalError("failed to write to Azure Blob", err.Error())
	}

	// Get a reference to the blob client for setting HTTP headers
	containerClient := s.client.ServiceClient().NewContainerClient(s.config.ContainerName)
	blobClient := containerClient.NewBlobClient(blobName)

	// Set HTTP headers (Content-Type)
	contentType := "application/json"
	_, err = blobClient.SetHTTPHeaders(ctx, blob.HTTPHeaders{
		BlobContentType: &contentType,
	}, nil)
	if err != nil {
		// Log the error but don't fail the whole operation if setting headers fails,
		// as the file itself is already saved.
		logging.WarnWithDetails("azure_blob", "Failed to set Content-Type on blob", err.Error(), map[string]any{"blob": blobName})
	}

	// Note: Azure Blob does not have user-defined metadata set easily on the main blob object like GCS attributes.
	// If user metadata is critical, we'd use blobClient.SetMetadata which takes map[string]*string.

	// Generate the full Azure reference path
	azureReference := fmt.Sprintf("az://%s/%s", s.config.ContainerName, blobName)

	logging.Info("azure_blob", "Successfully saved payment response to Azure Blob Storage", map[string]any{
		"azure_reference": azureReference,
		"container":       s.config.ContainerName,
		"blob_name":       blobName,
	})
	return azureReference, nil
}

// Close closes the Azure client. Azure SDK clients do not typically need closing,
// but included for structural parity with the GCS service.
func (s *AzureBlobService) Close() error {
	// No explicit close needed for azblob.Client.
	return nil
}

// generateBlobName generates a unique object name for a payment
func (s *AzureBlobService) generateBlobName(payment *common.Payment) string {
	timestamp := payment.CreatedAt.Format("2006/01/02")
	return fmt.Sprintf("%s/%s/payment_%d_%s.json",
		s.config.PaymentResponsePath, // Assuming this is defined in your Azure config too
		timestamp,
		payment.ID,
		string(payment.Status),
	)
}

// TestConnection tests the Azure Blob connection by trying to get container properties
func (s *AzureBlobService) TestConnection(ctx context.Context) error {
	containerClient := s.client.ServiceClient().NewContainerClient(s.config.ContainerName)

	// Try to get container properties to verify connectivity and permission
	_, err := containerClient.GetProperties(ctx, nil)

	if err != nil {
		return fmt.Errorf("azure blob connection test failed: %w", err)
	}

	logging.Info("azure_blob", "Azure Blob connection test successful", map[string]any{
		"container": s.config.ContainerName,
	})
	return nil
}
