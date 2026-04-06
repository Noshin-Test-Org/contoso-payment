package service

import (
	"context"
	"fmt"

	"cloud.google.com/go/storage"
	"google.golang.org/api/iterator"
	"google.golang.org/api/option"

	"contoso-payment/config"
	"contoso-payment/logging"
)

// CommonGCSService handles GCS operations against the contoso-common bucket
type CommonGCSService struct {
	client *storage.Client
	config *config.CommonGCSConfig
}

// NewCommonGCSService creates a new CommonGCSService
func NewCommonGCSService(ctx context.Context, cfg *config.CommonGCSConfig) (*CommonGCSService, error) {
	var client *storage.Client
	var err error

	if cfg.CredentialsFile != "" {
		client, err = storage.NewClient(ctx, option.WithCredentialsFile(cfg.CredentialsFile))
	} else {
		client, err = storage.NewClient(ctx)
	}

	if err != nil {
		return nil, fmt.Errorf("failed to create common GCS client: %w", err)
	}

	return &CommonGCSService{
		client: client,
		config: cfg,
	}, nil
}

// ListObjects lists all objects in the contoso-common bucket, returning their names
func (s *CommonGCSService) ListObjects(ctx context.Context) ([]string, error) {
	bucket := s.client.Bucket(s.config.BucketName)
	it := bucket.Objects(ctx, nil)

	var names []string
	for {
		attrs, err := it.Next()
		if err == iterator.Done {
			break
		}
		if err != nil {
			return nil, fmt.Errorf("failed to list objects in bucket %s: %w", s.config.BucketName, err)
		}
		names = append(names, attrs.Name)
	}

	logging.Info("common_gcs", "Listed objects in common bucket", map[string]any{
		"bucket": s.config.BucketName,
		"count":  len(names),
	})
	return names, nil
}

// Close closes the GCS client
func (s *CommonGCSService) Close() error {
	if s.client != nil {
		return s.client.Close()
	}
	return nil
}
