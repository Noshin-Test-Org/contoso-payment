package common

import "fmt"

// ErrorType represents the type of error
type ErrorType string

const (
	ErrorTypeValidation        ErrorType = "validation"
	ErrorTypeNotFound          ErrorType = "not_found"
	ErrorTypeDatabase          ErrorType = "database"
	ErrorTypeProcessor         ErrorType = "processor"
	ErrorTypeInternal          ErrorType = "internal"
	ErrorTypeServiceUnavailable ErrorType = "service_unavailable"
)

// Error represents a common-specific error
type Error struct {
	Type    ErrorType `json:"type"`
	Message string    `json:"message"`
	Details string    `json:"details,omitempty"`
}

func (e *Error) Error() string {
	if e.Details != "" {
		return fmt.Sprintf("%s: %s (%s)", e.Type, e.Message, e.Details)
	}
	return fmt.Sprintf("%s: %s", e.Type, e.Message)
}

// NewValidationError creates a new validation error
func NewValidationError(message string) *Error {
	return &Error{
		Type:    ErrorTypeValidation,
		Message: message,
	}
}

// NewNotFoundError creates a new not found error
func NewNotFoundError(resource string) *Error {
	return &Error{
		Type:    ErrorTypeNotFound,
		Message: fmt.Sprintf("%s not found", resource),
	}
}

// NewDatabaseError creates a new database error
func NewDatabaseError(message string, details string) *Error {
	return &Error{
		Type:    ErrorTypeDatabase,
		Message: message,
		Details: details,
	}
}

// NewProcessorError creates a new processor error
func NewProcessorError(message string, details string) *Error {
	return &Error{
		Type:    ErrorTypeProcessor,
		Message: message,
		Details: details,
	}
}

// NewServiceUnavailableError creates a new service unavailable error
func NewServiceUnavailableError(message string) *Error {
	return &Error{
		Type:    ErrorTypeServiceUnavailable,
		Message: message,
	}
}

// NewInternalError creates a new internal error
func NewInternalError(message string, details string) *Error {
	return &Error{
		Type:    ErrorTypeInternal,
		Message: message,
		Details: details,
	}
}
