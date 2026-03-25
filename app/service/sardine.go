package service

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"time"

	"github.com/xfabric-sec/terraform-rca-e2e/app/config"
	"github.com/xfabric-sec/terraform-rca-e2e/app/logging"
)

// SardineService handles fraud detection via Sardine's risk API
type SardineService struct {
	apiKey  string
	baseURL string
	client  *http.Client
}

// FraudCheckRequest represents the payload sent to Sardine's transaction risk endpoint
type FraudCheckRequest struct {
	CustomerID  string            `json:"customer_id"`
	Amount      int64             `json:"amount"`
	Currency    string            `json:"currency"`
	IPAddress   string            `json:"ip_address,omitempty"`
	Email       string            `json:"email,omitempty"`
	PaymentType string            `json:"payment_type,omitempty"`
	Metadata    map[string]string `json:"metadata,omitempty"`
}

// FraudCheckResponse represents Sardine's risk assessment response
type FraudCheckResponse struct {
	RiskLevel   string   `json:"risk_level"`   // "low", "medium", "high", "very_high"
	Score       float64  `json:"score"`         // 0-100, higher = more risky
	Signals     []string `json:"signals"`       // risk signal identifiers
	Action      string   `json:"action"`        // "allow", "block", "review"
	RequestID   string   `json:"request_id"`
	CheckpointID string  `json:"checkpoint_id"`
}

// NewSardineService creates a new Sardine fraud detection service
func NewSardineService(cfg *config.SardineConfig) (*SardineService, error) {
	if cfg.APIKey == "" {
		return nil, fmt.Errorf("sardine API key is required")
	}

	baseURL := cfg.BaseURL
	if baseURL == "" {
		baseURL = "https://api.sardine.ai"
	}

	return &SardineService{
		apiKey:  cfg.APIKey,
		baseURL: baseURL,
		client: &http.Client{
			Timeout: 10 * time.Second,
		},
	}, nil
}

// CheckTransactionRisk evaluates fraud risk for a payment transaction using
// Sardine's transaction risk scoring endpoint. The endpoint analyzes customer
// history, transaction velocity, device signals, and behavioral patterns to
// produce a composite risk score.
func (s *SardineService) CheckTransactionRisk(ctx context.Context, req *FraudCheckRequest) (*FraudCheckResponse, error) {
	payload, err := json.Marshal(req)
	if err != nil {
		return nil, fmt.Errorf("failed to marshal fraud check request: %w", err)
	}

	endpoint := fmt.Sprintf("%s/v1/risk/transaction", s.baseURL)

	httpReq, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(payload))
	if err != nil {
		return nil, fmt.Errorf("failed to create fraud check request: %w", err)
	}

	httpReq.Header.Set("Content-Type", "application/json")
	httpReq.Header.Set("Authorization", fmt.Sprintf("Bearer %s", s.apiKey))

	resp, err := s.client.Do(httpReq)
	if err != nil {
		return nil, fmt.Errorf("fraud check request failed: %w", err)
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, fmt.Errorf("failed to read fraud check response: %w", err)
	}

	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("sardine API returned status %d: %s", resp.StatusCode, string(body))
	}

	var fraudResp FraudCheckResponse
	if err := json.Unmarshal(body, &fraudResp); err != nil {
		return nil, fmt.Errorf("failed to parse fraud check response: %w", err)
	}

	logging.Info("sardine", "Transaction risk check completed", map[string]any{
		"customer_id":   req.CustomerID,
		"risk_level":    fraudResp.RiskLevel,
		"score":         fraudResp.Score,
		"action":        fraudResp.Action,
		"request_id":    fraudResp.RequestID,
		"signal_count":  len(fraudResp.Signals),
	})

	return &fraudResp, nil
}

// TestConnection verifies connectivity to the Sardine API
func (s *SardineService) TestConnection(ctx context.Context) error {
	endpoint := fmt.Sprintf("%s/v1/health", s.baseURL)

	req, err := http.NewRequestWithContext(ctx, http.MethodGet, endpoint, nil)
	if err != nil {
		return fmt.Errorf("failed to create health check request: %w", err)
	}

	req.Header.Set("Authorization", fmt.Sprintf("Bearer %s", s.apiKey))

	resp, err := s.client.Do(req)
	if err != nil {
		return fmt.Errorf("sardine health check failed: %w", err)
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("sardine health check returned status %d", resp.StatusCode)
	}

	logging.Info("sardine", "Sardine API connection test successful", map[string]any{
		"base_url": s.baseURL,
	})

	return nil
}
