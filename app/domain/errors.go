package domain

import "fmt"

// ErrorType represents the type of error
type ErrorType string

const (
	ErrorTypeValidation ErrorType = "validation"
	ErrorTypeNotFound   ErrorType = "not_found"
	ErrorTypeDatabase   ErrorType = "database"
	ErrorTypeProcessor  ErrorType = "processor"
	ErrorTypeInternal   ErrorType = "internal"
)

// DomainError represents a domain-specific error
type DomainError struct {
	Type    ErrorType `json:"type"`
	Message string    `json:"message"`
	Details string    `json:"details,omitempty"`
}

func (e *DomainError) Error() string {
	if e.Details != "" {
		return fmt.Sprintf("%s: %s (%s)", e.Type, e.Message, e.Details)
	}
	return fmt.Sprintf("%s: %s", e.Type, e.Message)
}

// NewValidationError creates a new validation error
func NewValidationError(message string) *DomainError {
	return &DomainError{
		Type:    ErrorTypeValidation,
		Message: message,
	}
}

// NewNotFoundError creates a new not found error
func NewNotFoundError(resource string) *DomainError {
	return &DomainError{
		Type:    ErrorTypeNotFound,
		Message: fmt.Sprintf("%s not found", resource),
	}
}

// NewDatabaseError creates a new database error
func NewDatabaseError(message string, details string) *DomainError {
	return &DomainError{
		Type:    ErrorTypeDatabase,
		Message: message,
		Details: details,
	}
}

// NewProcessorError creates a new processor error
func NewProcessorError(message string, details string) *DomainError {
	return &DomainError{
		Type:    ErrorTypeProcessor,
		Message: message,
		Details: details,
	}
}

// NewInternalError creates a new internal error
func NewInternalError(message string, details string) *DomainError {
	return &DomainError{
		Type:    ErrorTypeInternal,
		Message: message,
		Details: details,
	}
}
