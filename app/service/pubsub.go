package service

import (
	"context"
	"encoding/json"
	"fmt"
	"time"

	"cloud.google.com/go/pubsub"
	"github.com/xfabric-sec/terraform-rca-e2e/app/config"
	"github.com/xfabric-sec/terraform-rca-e2e/app/logging"
)

// PubSubService handles Pub/Sub operations
type PubSubService struct {
	client       *pubsub.Client
	topic        *pubsub.Topic
	subscription *pubsub.Subscription
	projectID    string
	topicName    string
	subName      string
}

// TestMessage represents a test message structure
type TestMessage struct {
	Message   string    `json:"message"`
	Timestamp time.Time `json:"timestamp"`
	Service   string    `json:"service"`
}

// NewPubSubService creates a new Pub/Sub service
func NewPubSubService(ctx context.Context, cfg *config.PubSubConfig) (*PubSubService, error) {
	if !cfg.Enabled {
		return nil, fmt.Errorf("Pub/Sub is not enabled")
	}

	// Create Pub/Sub client
	client, err := pubsub.NewClient(ctx, cfg.ProjectID)
	if err != nil {
		return nil, fmt.Errorf("failed to create Pub/Sub client: %w", err)
	}

	// Get topic
	topic := client.Topic(cfg.TopicName)
	exists, err := topic.Exists(ctx)
	if err != nil {
		return nil, fmt.Errorf("failed to check if topic exists: %w", err)
	}
	if !exists {
		return nil, fmt.Errorf("topic %s does not exist", cfg.TopicName)
	}

	// Get subscription
	subscription := client.Subscription(cfg.SubscriptionName)
	exists, err = subscription.Exists(ctx)
	if err != nil {
		return nil, fmt.Errorf("failed to check if subscription exists: %w", err)
	}
	if !exists {
		return nil, fmt.Errorf("subscription %s does not exist", cfg.SubscriptionName)
	}

	return &PubSubService{
		client:       client,
		topic:        topic,
		subscription: subscription,
		projectID:    cfg.ProjectID,
		topicName:    cfg.TopicName,
		subName:      cfg.SubscriptionName,
	}, nil
}

// SendTestMessage sends a test message to the topic
func (p *PubSubService) SendTestMessage(ctx context.Context, serviceName string) error {
	testMsg := TestMessage{
		Message:   fmt.Sprintf("Test message from %s service", serviceName),
		Timestamp: time.Now(),
		Service:   serviceName,
	}

	// Marshal message to JSON
	msgData, err := json.Marshal(testMsg)
	if err != nil {
		return fmt.Errorf("failed to marshal test message: %w", err)
	}

	// Publish message
	result := p.topic.Publish(ctx, &pubsub.Message{
		Data: msgData,
		Attributes: map[string]string{
			"service":      serviceName,
			"message_type": "test",
			"timestamp":    time.Now().Format(time.RFC3339),
		},
	})

	// Wait for message to be published
	messageID, err := result.Get(ctx)
	if err != nil {
		return fmt.Errorf("failed to publish test message: %w", err)
	}

	logging.Info("pubsub", "Test message sent successfully", map[string]any{
		"topic_name": p.topicName,
		"message_id": messageID,
		"service":    serviceName,
		"message":    testMsg.Message,
		"timestamp":  testMsg.Timestamp,
	})

	return nil
}

// StartMessageConsumer starts consuming messages from the subscription
func (p *PubSubService) StartMessageConsumer(ctx context.Context, serviceName string) error {
	logging.Info("pubsub", "Starting message consumer", map[string]any{
		"subscription_name": p.subName,
		"topic_name":        p.topicName,
		"service":           serviceName,
	})

	// Start receiving messages
	err := p.subscription.Receive(ctx, func(ctx context.Context, msg *pubsub.Message) {
		// Log received message
		logging.Info("pubsub", "Message received", map[string]any{
			"message_id":   msg.ID,
			"data":         string(msg.Data),
			"attributes":   msg.Attributes,
			"publish_time": msg.PublishTime,
			"service":      serviceName,
		})

		// Try to parse as TestMessage
		var testMsg TestMessage
		if err := json.Unmarshal(msg.Data, &testMsg); err == nil {
			logging.Info("pubsub", "Parsed test message", map[string]any{
				"message":   testMsg.Message,
				"timestamp": testMsg.Timestamp,
				"service":   testMsg.Service,
			})
		}

		// Acknowledge the message
		msg.Ack()
		logging.Info("pubsub", "Message acknowledged", map[string]any{
			"message_id": msg.ID,
			"service":    serviceName,
		})
	})

	if err != nil {
		return fmt.Errorf("failed to receive messages: %w", err)
	}

	return nil
}

// Close closes the Pub/Sub client
func (p *PubSubService) Close() error {
	if p.client != nil {
		return p.client.Close()
	}
	return nil
}

// PublishPaymentResponse publishes a payment response to the topic
func (p *PubSubService) PublishPaymentResponse(ctx context.Context, payment interface{}) error {
	// Marshal payment to JSON
	msgData, err := json.Marshal(payment)
	if err != nil {
		return fmt.Errorf("failed to marshal payment response: %w", err)
	}

	// Publish message
	result := p.topic.Publish(ctx, &pubsub.Message{
		Data: msgData,
		Attributes: map[string]string{
			"message_type": "payment_response",
			"timestamp":    time.Now().Format(time.RFC3339),
		},
	})

	// Wait for message to be published
	messageID, err := result.Get(ctx)
	if err != nil {
		return fmt.Errorf("failed to publish payment response: %w", err)
	}

	logging.Info("pubsub", "Payment response published successfully", map[string]any{
		"topic_name": p.topicName,
		"message_id": messageID,
	})

	return nil
}

// TestConnection tests the Pub/Sub connection
func (p *PubSubService) TestConnection(ctx context.Context) error {
	// Test topic access
	exists, err := p.topic.Exists(ctx)
	if err != nil {
		return fmt.Errorf("failed to check topic existence: %w", err)
	}
	if !exists {
		return fmt.Errorf("topic %s does not exist", p.topicName)
	}

	// Test subscription access
	exists, err = p.subscription.Exists(ctx)
	if err != nil {
		return fmt.Errorf("failed to check subscription existence: %w", err)
	}
	if !exists {
		return fmt.Errorf("subscription %s does not exist", p.subName)
	}

	logging.Info("pubsub", "Pub/Sub connection test successful", map[string]any{
		"topic_name":        p.topicName,
		"subscription_name": p.subName,
		"project_id":        p.projectID,
	})

	return nil
}
