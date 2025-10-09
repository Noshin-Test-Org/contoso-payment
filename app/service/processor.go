package service

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"math/rand"
	"net/http"
	"time"

	"github.com/example/rca-e2e-app/config"
	"github.com/example/rca-e2e-app/domain"
)

// PaymentProcessor handles communication with the payment processor
type PaymentProcessor struct {
	config *config.PaymentConfig
	client *http.Client
}

// NewPaymentProcessor creates a new payment processor client
func NewPaymentProcessor(cfg *config.PaymentConfig) *PaymentProcessor {
	return &PaymentProcessor{
		config: cfg,
		client: &http.Client{
			Timeout: cfg.ProcessorTimeout,
		},
	}
}

// ProcessPayment sends a payment request to the processor
func (p *PaymentProcessor) ProcessPayment(ctx context.Context, req *domain.ProcessorRequest) (*domain.ProcessorResponse, error) {
	// Since this is a fake processor, we'll simulate the behavior
	response, err := p.simulateProcessorCall(ctx, req)

	if err != nil {
		return nil, domain.NewProcessorError("processor request failed", err.Error())
	}

	return response, nil
}

// simulateProcessorCall simulates a call to a fake payment processor
func (p *PaymentProcessor) simulateProcessorCall(ctx context.Context, req *domain.ProcessorRequest) (*domain.ProcessorResponse, error) {
	// Simulate network delay
	delay := time.Duration(rand.Intn(500)+100) * time.Millisecond
	select {
	case <-time.After(delay):
	case <-ctx.Done():
		return nil, ctx.Err()
	}

	// Simulate different response scenarios based on amount
	var status, message string
	transactionID := fmt.Sprintf("txn_%d_%d", time.Now().Unix(), rand.Intn(10000))

	switch {
	case req.Amount < 100: // Amounts less than $1.00 fail
		status = "failed"
		message = "Amount too small"
	case req.Amount > 100000: // Amounts greater than $1000.00 fail
		status = "failed"
		message = "Amount too large"
	case req.Currency != "USD" && req.Currency != "EUR" && req.Currency != "GBP":
		status = "failed"
		message = "Unsupported currency"
	case rand.Float32() < 0.05: // 5% random failure rate
		status = "failed"
		message = "Random processor failure"
	default:
		status = "success"
		message = "Payment processed successfully"
	}

	response := &domain.ProcessorResponse{
		TransactionID: transactionID,
		Status:        status,
		Message:       message,
		Data: map[string]interface{}{
			"processed_at": time.Now().Unix(),
			"processor_id": "fake-processor-v1",
		},
	}

	return response, nil
}

// realProcessorCall would be used for actual processor integration
func (p *PaymentProcessor) realProcessorCall(ctx context.Context, req *domain.ProcessorRequest) (*domain.ProcessorResponse, error) {
	// Marshal request
	reqBody, err := json.Marshal(req)
	if err != nil {
		return nil, fmt.Errorf("failed to marshal request: %w", err)
	}

	// Create HTTP request
	httpReq, err := http.NewRequestWithContext(ctx, "POST", p.config.ProcessorURL+"/process", bytes.NewBuffer(reqBody))
	if err != nil {
		return nil, fmt.Errorf("failed to create request: %w", err)
	}

	httpReq.Header.Set("Content-Type", "application/json")
	httpReq.Header.Set("User-Agent", "payment-service/1.0")

	// Send request
	httpResp, err := p.client.Do(httpReq)
	if err != nil {
		return nil, fmt.Errorf("failed to send request: %w", err)
	}
	defer httpResp.Body.Close()

	// Check status code
	if httpResp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("processor returned status %d", httpResp.StatusCode)
	}

	// Parse response
	var processorResp domain.ProcessorResponse
	if err := json.NewDecoder(httpResp.Body).Decode(&processorResp); err != nil {
		return nil, fmt.Errorf("failed to decode response: %w", err)
	}

	return &processorResp, nil
}
