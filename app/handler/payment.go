package handler

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"strconv"
	"time"

	"github.com/go-chi/chi/v5"

	"contoso-payment/common"
	"contoso-payment/logging"
	"contoso-payment/metrics"
	"contoso-payment/service"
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
	start := time.Now()
	defer func() {
		metrics.RecordRequestDuration(r.Method, "/make-payment", time.Since(start))
		if statusCode >= 200 && statusCode < 300 {
			metrics.RecordSuccessfulRequest()
		} else if statusCode != 0 {
			metrics.RecordFailedRequest("/make-payment")
		}
	}()

	logging.InfoWithAddr("payment", "Processing payment request", r.RemoteAddr, nil)

	var req common.PaymentRequest
	if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
		logging.ErrorWithAddr("payment", "Invalid payment request body", r.RemoteAddr, map[string]any{"error": err.Error()})
		statusCode = http.StatusBadRequest
		h.respondWithError(w, http.StatusBadRequest, "Invalid request body", err.Error())
		return
	}

	logging.InfoWithAddr("payment", "Payment request details", r.RemoteAddr, map[string]any{
		"amount":   req.Amount,
		"currency": req.Currency,
	})

	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()

	resp, err := h.paymentService.ProcessPayment(ctx, &req)
	if err != nil {
		// Check if it's a validation error and log as warning instead of error
		var domainErr *common.Error
		if errors.As(err, &domainErr) && domainErr.Type == common.ErrorTypeValidation {
			logging.WarnWithAddrAndDetails("payment", "Payment processing failed due to validation", r.RemoteAddr, err.Error(), map[string]any{
				"amount":   req.Amount,
				"currency": req.Currency,
			})
		} else {
			logging.ErrorWithAddrAndDetails("payment", "Payment processing failed", r.RemoteAddr, err.Error(), map[string]any{
				"amount":   req.Amount,
				"currency": req.Currency,
			})
		}
		statusCode = h.getHTTPStatusFromDomainError(err)
		h.respondWithDomainError(w, err)
		return
	}

	// Log based on actual payment status, not just absence of system errors
	if resp.Status == common.PaymentStatusSuccess {
		logging.InfoWithAddr("payment", "Payment processed successfully", r.RemoteAddr, map[string]any{
			"payment_id": resp.ID,
			"status":     resp.Status,
			"amount":     resp.Amount,
			"currency":   resp.Currency,
		})
	} else {
		logging.WarnWithAddr("payment", "Payment processing completed with failure", r.RemoteAddr, map[string]any{
			"payment_id": resp.ID,
			"status":     resp.Status,
			"amount":     resp.Amount,
			"currency":   resp.Currency,
			"message":    resp.Message,
		})
	}

	statusCode = http.StatusOK
	h.respondWithJSON(w, http.StatusOK, resp)
}

// GetPayment handles GET /payments/{id} requests
func (h *PaymentHandler) GetPayment(w http.ResponseWriter, r *http.Request) {
	var statusCode int
	start := time.Now()
	defer func() {
		metrics.RecordRequestDuration(r.Method, "/payments/{id}", time.Since(start))
		if statusCode >= 200 && statusCode < 300 {
			metrics.RecordSuccessfulRequest()
		} else if statusCode != 0 {
			metrics.RecordFailedRequest("/payments/{id}")
		}
	}()

	idStr := chi.URLParam(r, "id")
	logging.InfoWithAddr("payment", "Retrieving payment by ID", r.RemoteAddr, map[string]any{"payment_id": idStr})

	id, err := strconv.ParseInt(idStr, 10, 64)
	if err != nil {
		logging.ErrorWithAddr("payment", "Invalid payment ID format", r.RemoteAddr, map[string]any{"payment_id": idStr, "error": err.Error()})
		statusCode = http.StatusBadRequest
		h.respondWithError(w, http.StatusBadRequest, "Invalid payment ID", err.Error())
		return
	}

	payment, err := h.paymentService.GetPayment(id)
	if err != nil {
		logging.ErrorWithAddrAndDetails("payment", "Failed to retrieve payment", r.RemoteAddr, err.Error(), map[string]any{
			"payment_id": id,
		})
		statusCode = h.getHTTPStatusFromDomainError(err)
		h.respondWithDomainError(w, err)
		return
	}

	logging.InfoWithAddr("payment", "Successfully retrieved payment", r.RemoteAddr, map[string]any{
		"payment_id": payment.ID,
		"status":     payment.Status,
		"amount":     payment.Amount,
		"currency":   payment.Currency,
	})

	statusCode = http.StatusOK
	h.respondWithJSON(w, http.StatusOK, payment)
}

// ListPayments handles GET /payments requests - only returns database results
func (h *PaymentHandler) ListPayments(w http.ResponseWriter, r *http.Request) {
	var statusCode int
	start := time.Now()
	defer func() {
		metrics.RecordRequestDuration(r.Method, "/payments", time.Since(start))
		if statusCode >= 200 && statusCode < 300 {
			metrics.RecordSuccessfulRequest()
		} else if statusCode != 0 {
			metrics.RecordFailedRequest("/payments")
		}
	}()

	// Parse query parameters
	limitStr := r.URL.Query().Get("limit")
	offsetStr := r.URL.Query().Get("offset")

	logging.InfoWithAddr("payment", "Listing payments request", r.RemoteAddr, map[string]any{
		"limit_param":  limitStr,
		"offset_param": offsetStr,
	})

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

	logging.InfoWithAddr("payment", "Querying payments", r.RemoteAddr, map[string]any{
		"limit":  limit,
		"offset": offset,
	})

	payments, err := h.paymentService.ListPayments(limit, offset)
	if err != nil {
		logging.ErrorWithAddrAndDetails("payment", "Failed to list payments", r.RemoteAddr, err.Error(), map[string]any{
			"limit":  limit,
			"offset": offset,
		})
		statusCode = h.getHTTPStatusFromDomainError(err)
		h.respondWithDomainError(w, err)
		return
	}

	logging.InfoWithAddr("payment", "Successfully retrieved payments", r.RemoteAddr, map[string]any{
		"count":  len(payments),
		"limit":  limit,
		"offset": offset,
	})

	response := map[string]any{
		"payments": payments,
		"limit":    limit,
		"offset":   offset,
		"count":    len(payments),
	}

	statusCode = http.StatusOK
	h.respondWithJSON(w, http.StatusOK, response)
}

// ListPaymentsSlow handles GET /payments_slow requests - uses pg_sleep for connection pool saturation testing
func (h *PaymentHandler) ListPaymentsSlow(w http.ResponseWriter, r *http.Request) {
	var statusCode int
	start := time.Now()
	defer func() {
		metrics.RecordRequestDuration(r.Method, "/payments_slow", time.Since(start))
		if statusCode >= 200 && statusCode < 300 {
			metrics.RecordSuccessfulRequest()
		} else if statusCode != 0 {
			metrics.RecordFailedRequest("/payments_slow")
		}
	}()

	limitStr := r.URL.Query().Get("limit")
	offsetStr := r.URL.Query().Get("offset")
	sleepInMsStr := r.URL.Query().Get("sleep_in_ms")

	limit := 20
	if limitStr != "" {
		if parsedLimit, err := strconv.Atoi(limitStr); err == nil && parsedLimit > 0 {
			limit = parsedLimit
		}
	}

	offset := 0
	if offsetStr != "" {
		if parsedOffset, err := strconv.Atoi(offsetStr); err == nil && parsedOffset >= 0 {
			offset = parsedOffset
		}
	}

	sleepInMs := 1000
	if sleepInMsStr != "" {
		if parsedSleep, err := strconv.Atoi(sleepInMsStr); err == nil && parsedSleep > 0 {
			sleepInMs = parsedSleep
		}
	}

	payments, err := h.paymentService.ListPaymentsSlow(limit, offset, sleepInMs)
	if err != nil {
		logging.ErrorWithAddrAndDetails("payment", "Failed to list payments (slow)", r.RemoteAddr, err.Error(), nil)
		statusCode = h.getHTTPStatusFromDomainError(err)
		h.respondWithDomainError(w, err)
		return
	}

	response := map[string]any{
		"payments":    payments,
		"limit":       limit,
		"offset":      offset,
		"count":       len(payments),
		"sleep_in_ms": sleepInMs,
	}

	statusCode = http.StatusOK
	h.respondWithJSON(w, http.StatusOK, response)
}

// CountAmount handles GET /count_amount requests.
func (h *PaymentHandler) CountAmount(w http.ResponseWriter, r *http.Request) {
	var statusCode int
	start := time.Now()
	defer func() {
		metrics.RecordRequestDuration(r.Method, "/count_amount", time.Since(start))
		if statusCode >= 200 && statusCode < 300 {
			metrics.RecordSuccessfulRequest()
		} else if statusCode != 0 {
			metrics.RecordFailedRequest("/count_amount")
		}
	}()

	result, err := h.paymentService.CountAmount()
	if err != nil {
		logging.ErrorWithAddrAndDetails("payment", "Failed to run join query", r.RemoteAddr, err.Error(), nil)
		statusCode = h.getHTTPStatusFromDomainError(err)
		h.respondWithDomainError(w, err)
		return
	}

	result["duration_ms"] = time.Since(start).Milliseconds()
	statusCode = http.StatusOK
	h.respondWithJSON(w, http.StatusOK, result)
}

// VerifyPayment handles GET /payments/{id}/verify requests
func (h *PaymentHandler) VerifyPayment(w http.ResponseWriter, r *http.Request) {
	var statusCode int
	start := time.Now()
	defer func() {
		metrics.RecordRequestDuration(r.Method, "/payments/{id}/verify", time.Since(start))
		if statusCode >= 200 && statusCode < 300 {
			metrics.RecordSuccessfulRequest()
		} else if statusCode != 0 {
			metrics.RecordFailedRequest("/payments/{id}/verify")
		}
	}()

	idStr := chi.URLParam(r, "id")
	logging.InfoWithAddr("verification", "Verifying payment across stores", r.RemoteAddr, map[string]any{"payment_id": idStr})

	id, err := strconv.ParseInt(idStr, 10, 64)
	if err != nil {
		statusCode = http.StatusBadRequest
		h.respondWithError(w, http.StatusBadRequest, "Invalid payment ID", err.Error())
		return
	}

	ctx, cancel := context.WithTimeout(r.Context(), 15*time.Second)
	defer cancel()

	result, err := h.paymentService.VerifyPayment(ctx, id)
	if err != nil {
		statusCode = h.getHTTPStatusFromDomainError(err)
		h.respondWithDomainError(w, err)
		return
	}

	logging.InfoWithAddr("verification", "Payment verification complete", r.RemoteAddr, map[string]any{
		"payment_id": id,
		"verified":   result.Verified,
	})

	statusCode = http.StatusOK
	h.respondWithJSON(w, http.StatusOK, result)
}

// respondWithJSON sends a JSON response
func (h *PaymentHandler) respondWithJSON(w http.ResponseWriter, statusCode int, payload any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(statusCode)
	_ = json.NewEncoder(w).Encode(payload)
}

// respondWithError sends an error response
func (h *PaymentHandler) respondWithError(w http.ResponseWriter, statusCode int, message, details string) {
	errorResponse := map[string]any{
		"error": map[string]any{
			"message": message,
			"details": details,
		},
	}
	h.respondWithJSON(w, statusCode, errorResponse)
}

// respondWithDomainError sends a common error response
func (h *PaymentHandler) respondWithDomainError(w http.ResponseWriter, err error) {
	var domainErr *common.Error
	if errors.As(err, &domainErr) {
		statusCode := h.getHTTPStatusFromDomainError(domainErr)
		h.respondWithJSON(w, statusCode, map[string]any{
			"error": domainErr,
		})
		return
	}

	// Fallback for non-common errors
	h.respondWithError(w, http.StatusInternalServerError, "Internal server error", err.Error())
}

// getHTTPStatusFromDomainError maps common errors to HTTP status codes
func (h *PaymentHandler) getHTTPStatusFromDomainError(err error) int {
	var domainErr *common.Error
	if errors.As(err, &domainErr) {
		switch domainErr.Type {
		case common.ErrorTypeValidation:
			return http.StatusBadRequest
		case common.ErrorTypeNotFound:
			return http.StatusNotFound
		case common.ErrorTypeProcessor:
			return http.StatusBadGateway
		case common.ErrorTypeDatabase:
			return http.StatusInternalServerError
		case common.ErrorTypeServiceUnavailable:
			return http.StatusServiceUnavailable
		default:
			return http.StatusInternalServerError
		}
	}
	return http.StatusInternalServerError
}
