package service

import (
	"context"
	"fmt"
	"math/rand"
	"time"

	"github.com/xfabric-sec/terraform-rca-e2e/app/common"
	"github.com/xfabric-sec/terraform-rca-e2e/app/config"
)

// PaymentProcessor handles communication with the payment processor
type PaymentProcessor struct {
	config *config.PaymentConfig
}

// NewPaymentProcessor creates a new payment processor client
func NewPaymentProcessor(cfg *config.PaymentConfig) *PaymentProcessor {
	return &PaymentProcessor{
		config: cfg,
	}
}

// ProcessPayment sends a payment request to the processor
func (p *PaymentProcessor) ProcessPayment(ctx context.Context, req *common.ProcessorRequest) (*common.ProcessorResponse, error) {
	// Since this is a fake processor, we'll simulate the behavior
	response, err := p.simulateProcessorCall(ctx, req)

	if err != nil {
		return nil, common.NewProcessorError("processor request failed", err.Error())
	}

	return response, nil
}

// simulateProcessorCall simulates a call to a fake payment processor
func (p *PaymentProcessor) simulateProcessorCall(ctx context.Context, req *common.ProcessorRequest) (*common.ProcessorResponse, error) {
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

	response := &common.ProcessorResponse{
		TransactionID: transactionID,
		Status:        status,
		Message:       message,
		Data: map[string]any{
			"processed_at": time.Now().Unix(),
			"processor_id": "fake-processor-v1",
		},
	}

	return response, nil
}
