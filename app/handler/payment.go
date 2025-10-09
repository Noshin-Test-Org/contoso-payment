package handler

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"strconv"
	"time"

	"github.com/go-chi/chi/v5"

	"github.com/example/rca-e2e-app/domain"
	"github.com/example/rca-e2e-app/metrics"
	"github.com/example/rca-e2e-app/service"
)

// PaymentHandler handles payment-related HTTP requests
type PaymentHandler struct {
	paymentService *service.PaymentService
}

// NewPaymentHandler creates a new payment handler
func NewPaymentHandler(paymentService *service.PaymentService) *PaymentHandler {
	return &PaymentHandler{
		paymentService: paymentService,
	}
}

// MakePayment handles POST /make-payment requests
func (h *PaymentHandler) MakePayment(w http.ResponseWriter, r *http.Request) {
	var statusCode int
	defer func() {
		metrics.RecordHTTPRequest(statusCode)
	}()

	var req domain.PaymentRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		statusCode = http.StatusBadRequest
		h.respondWithError(w, http.StatusBadRequest, "Invalid request body", err.Error())
		return
	}

	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()

	resp, err := h.paymentService.ProcessPayment(ctx, &req)
	if err != nil {
		statusCode = h.getHTTPStatusFromDomainError(err)
		h.respondWithDomainError(w, err)
		return
	}

	statusCode = http.StatusOK
	h.respondWithJSON(w, http.StatusOK, resp)
}

// GetPayment handles GET /payments/{id} requests
func (h *PaymentHandler) GetPayment(w http.ResponseWriter, r *http.Request) {
	var statusCode int
	defer func() {
		metrics.RecordHTTPRequest(statusCode)
	}()

	idStr := chi.URLParam(r, "id")
	id, err := strconv.ParseInt(idStr, 10, 64)
	if err != nil {
		statusCode = http.StatusBadRequest
		h.respondWithError(w, http.StatusBadRequest, "Invalid payment ID", err.Error())
		return
	}

	ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
	defer cancel()

	payment, err := h.paymentService.GetPayment(ctx, id)
	if err != nil {
		statusCode = h.getHTTPStatusFromDomainError(err)
		h.respondWithDomainError(w, err)
		return
	}

	statusCode = http.StatusOK
	h.respondWithJSON(w, http.StatusOK, payment)
}

// ListPayments handles GET /payments requests - only returns database results
func (h *PaymentHandler) ListPayments(w http.ResponseWriter, r *http.Request) {
	var statusCode int
	defer func() {
		metrics.RecordHTTPRequest(statusCode)
	}()

	// Parse query parameters
	limitStr := r.URL.Query().Get("limit")
	offsetStr := r.URL.Query().Get("offset")

	limit := 20 // default
	if limitStr != "" {
		if parsedLimit, err := strconv.Atoi(limitStr); err == nil && parsedLimit > 0 {
			limit = parsedLimit
		}
	}

	offset := 0 // default
	if offsetStr != "" {
		if parsedOffset, err := strconv.Atoi(offsetStr); err == nil && parsedOffset >= 0 {
			offset = parsedOffset
		}
	}

	ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
	defer cancel()

	payments, err := h.paymentService.ListPayments(ctx, limit, offset)
	if err != nil {
		statusCode = h.getHTTPStatusFromDomainError(err)
		h.respondWithDomainError(w, err)
		return
	}

	response := map[string]interface{}{
		"payments": payments,
		"limit":    limit,
		"offset":   offset,
		"count":    len(payments),
	}

	statusCode = http.StatusOK
	h.respondWithJSON(w, http.StatusOK, response)
}

// GetPaymentResponseFromGCS handles GET /payments/{id}/gcs-response requests
func (h *PaymentHandler) GetPaymentResponseFromGCS(w http.ResponseWriter, r *http.Request) {
	var statusCode int
	defer func() {
		metrics.RecordHTTPRequest(statusCode)
	}()

	idStr := chi.URLParam(r, "id")
	_, err := strconv.ParseInt(idStr, 10, 64)
	if err != nil {
		statusCode = http.StatusBadRequest
		h.respondWithError(w, http.StatusBadRequest, "Invalid payment ID", err.Error())
		return
	}

	// This endpoint shows the GCS file reference stored in the database
	// For now, we'll return a not implemented response
	statusCode = http.StatusNotImplemented
	h.respondWithError(w, http.StatusNotImplemented, "GCS response retrieval not yet implemented", "")
}

// respondWithJSON sends a JSON response
func (h *PaymentHandler) respondWithJSON(w http.ResponseWriter, statusCode int, payload interface{}) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(statusCode)
	_ = json.NewEncoder(w).Encode(payload)
}

// respondWithError sends an error response
func (h *PaymentHandler) respondWithError(w http.ResponseWriter, statusCode int, message, details string) {
	errorResponse := map[string]interface{}{
		"error": map[string]interface{}{
			"message": message,
			"details": details,
		},
	}
	h.respondWithJSON(w, statusCode, errorResponse)
}

// respondWithDomainError sends a domain error response
func (h *PaymentHandler) respondWithDomainError(w http.ResponseWriter, err error) {
	var domainErr *domain.DomainError
	if errors.As(err, &domainErr) {
		statusCode := h.getHTTPStatusFromDomainError(domainErr)
		h.respondWithJSON(w, statusCode, map[string]interface{}{
			"error": domainErr,
		})
		return
	}

	// Fallback for non-domain errors
	h.respondWithError(w, http.StatusInternalServerError, "Internal server error", err.Error())
}

// getHTTPStatusFromDomainError maps domain errors to HTTP status codes
func (h *PaymentHandler) getHTTPStatusFromDomainError(err error) int {
	var domainErr *domain.DomainError
	if errors.As(err, &domainErr) {
		switch domainErr.Type {
		case domain.ErrorTypeValidation:
			return http.StatusBadRequest
		case domain.ErrorTypeNotFound:
			return http.StatusNotFound
		case domain.ErrorTypeProcessor:
			return http.StatusBadGateway
		case domain.ErrorTypeDatabase:
			return http.StatusInternalServerError
		default:
			return http.StatusInternalServerError
		}
	}
	return http.StatusInternalServerError
}
