package service

import (
	"context"
	"encoding/base64"
	"fmt"

	kms "cloud.google.com/go/kms/apiv1"
	"cloud.google.com/go/kms/apiv1/kmspb"
	"github.com/xfabric-sec/terraform-rca-e2e/app/config"
	"github.com/xfabric-sec/terraform-rca-e2e/app/logging"
)

// KMSService handles encryption and decryption using Cloud KMS
type KMSService struct {
	client    *kms.KeyManagementClient
	keyName   string
	projectID string
	location  string
	keyRing   string
	cryptoKey string
}

// NewKMSService creates a new KMS service
func NewKMSService(ctx context.Context, cfg *config.KMSConfig) (*KMSService, error) {
	if !cfg.Enabled {
		return nil, fmt.Errorf("KMS is not enabled")
	}

	// Create KMS client
	client, err := kms.NewKeyManagementClient(ctx)
	if err != nil {
		return nil, fmt.Errorf("failed to create KMS client: %w", err)
	}

	// Build full key name: projects/{project}/locations/{location}/keyRings/{keyring}/cryptoKeys/{key}
	keyName := fmt.Sprintf("projects/%s/locations/%s/keyRings/%s/cryptoKeys/%s",
		cfg.ProjectID, cfg.Location, cfg.KeyRing, cfg.CryptoKey)

	return &KMSService{
		client:    client,
		keyName:   keyName,
		projectID: cfg.ProjectID,
		location:  cfg.Location,
		keyRing:   cfg.KeyRing,
		cryptoKey: cfg.CryptoKey,
	}, nil
}

// TestConnection tests the KMS connection
func (k *KMSService) TestConnection(ctx context.Context) error {
	// Try to get the crypto key to verify access
	req := &kmspb.GetCryptoKeyRequest{
		Name: k.keyName,
	}

	_, err := k.client.GetCryptoKey(ctx, req)
	if err != nil {
		return fmt.Errorf("failed to access KMS key: %w", err)
	}

	logging.Info("kms", "KMS connection test successful", map[string]any{
		"key_name":   k.keyName,
		"project_id": k.projectID,
		"location":   k.location,
	})

	return nil
}

// Encrypt encrypts plaintext data using KMS
func (k *KMSService) Encrypt(ctx context.Context, plaintext []byte) (string, error) {
	req := &kmspb.EncryptRequest{
		Name:      k.keyName,
		Plaintext: plaintext,
	}

	result, err := k.client.Encrypt(ctx, req)
	if err != nil {
		return "", fmt.Errorf("failed to encrypt data: %w", err)
	}

	// Return base64 encoded ciphertext for easy storage
	encoded := base64.StdEncoding.EncodeToString(result.Ciphertext)

	logging.Info("kms", "Data encrypted successfully", map[string]any{
		"plaintext_size":  len(plaintext),
		"ciphertext_size": len(result.Ciphertext),
	})

	return encoded, nil
}

// EncryptString encrypts a string using KMS
func (k *KMSService) EncryptString(ctx context.Context, plaintext string) (string, error) {
	return k.Encrypt(ctx, []byte(plaintext))
}

// Decrypt decrypts ciphertext data using KMS
func (k *KMSService) Decrypt(ctx context.Context, ciphertextBase64 string) ([]byte, error) {
	// Decode base64 ciphertext
	ciphertext, err := base64.StdEncoding.DecodeString(ciphertextBase64)
	if err != nil {
		return nil, fmt.Errorf("failed to decode ciphertext: %w", err)
	}

	req := &kmspb.DecryptRequest{
		Name:       k.keyName,
		Ciphertext: ciphertext,
	}

	result, err := k.client.Decrypt(ctx, req)
	if err != nil {
		return nil, fmt.Errorf("failed to decrypt data: %w", err)
	}

	logging.Info("kms", "Data decrypted successfully", map[string]any{
		"ciphertext_size": len(ciphertext),
		"plaintext_size":  len(result.Plaintext),
	})

	return result.Plaintext, nil
}

// DecryptString decrypts a string using KMS
func (k *KMSService) DecryptString(ctx context.Context, ciphertextBase64 string) (string, error) {
	plaintext, err := k.Decrypt(ctx, ciphertextBase64)
	if err != nil {
		return "", err
	}
	return string(plaintext), nil
}

// EncryptSensitiveData encrypts sensitive payment data (credit cards, tokens, etc.)
func (k *KMSService) EncryptSensitiveData(ctx context.Context, data map[string]interface{}) (map[string]string, error) {
	encrypted := make(map[string]string)

	for key, value := range data {
		// Convert value to string
		valueStr := fmt.Sprintf("%v", value)

		// Encrypt the value
		ciphertext, err := k.EncryptString(ctx, valueStr)
		if err != nil {
			return nil, fmt.Errorf("failed to encrypt field %s: %w", key, err)
		}

		encrypted[key] = ciphertext
	}

	logging.Info("kms", "Sensitive data encrypted", map[string]any{
		"field_count": len(encrypted),
	})

	return encrypted, nil
}

// DecryptSensitiveData decrypts encrypted sensitive data
func (k *KMSService) DecryptSensitiveData(ctx context.Context, encryptedData map[string]string) (map[string]string, error) {
	decrypted := make(map[string]string)

	for key, ciphertext := range encryptedData {
		plaintext, err := k.DecryptString(ctx, ciphertext)
		if err != nil {
			return nil, fmt.Errorf("failed to decrypt field %s: %w", key, err)
		}

		decrypted[key] = plaintext
	}

	logging.Info("kms", "Sensitive data decrypted", map[string]any{
		"field_count": len(decrypted),
	})

	return decrypted, nil
}

// Close closes the KMS client
func (k *KMSService) Close() error {
	if k.client != nil {
		if err := k.client.Close(); err != nil {
			logging.Warn("kms", "Failed to close KMS client", map[string]any{
				"error": err.Error(),
			})
			return err
		}
		logging.Info("kms", "KMS client closed successfully", nil)
	}
	return nil
}
