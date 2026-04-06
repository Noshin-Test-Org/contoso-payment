package handler

import (
	"context"
	"encoding/json"
	"net/http"
	"time"

	"contoso-payment/logging"
	"contoso-payment/service"
)

// CommonGCSHandler handles common GCS HTTP requests
type CommonGCSHandler struct {
	commonGCSService *service.CommonGCSService
}

// NewCommonGCSHandler creates a new CommonGCSHandler
func NewCommonGCSHandler(commonGCSService *service.CommonGCSService) *CommonGCSHandler {
	return &CommonGCSHandler{
		commonGCSService: commonGCSService,
	}
}

// ListObjects handles GET /common-objects requests
func (h *CommonGCSHandler) ListObjects(w http.ResponseWriter, r *http.Request) {
	if h.commonGCSService == nil {
		h.respondWithError(w, http.StatusServiceUnavailable, "Common GCS service unavailable", "COMMON_GCS_BUCKET_NAME is not configured")
		return
	}

	logging.InfoWithAddr("common_gcs", "Listing objects in common bucket", r.RemoteAddr, nil)

	ctx, cancel := context.WithTimeout(r.Context(), 30*time.Second)
	defer cancel()

	names, err := h.commonGCSService.ListObjects(ctx)
	if err != nil {
		logging.ErrorWithAddrAndDetails("common_gcs", "Failed to list objects", r.RemoteAddr, err.Error(), nil)
		h.respondWithError(w, http.StatusInternalServerError, "Failed to list objects", "an internal error occurred")
		return
	}

	logging.InfoWithAddr("common_gcs", "Successfully listed common bucket objects", r.RemoteAddr, map[string]any{
		"count": len(names),
	})

	h.respondWithJSON(w, http.StatusOK, map[string]any{
		"objects": names,
		"count":   len(names),
	})
}

func (h *CommonGCSHandler) respondWithJSON(w http.ResponseWriter, statusCode int, payload any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(statusCode)
	_ = json.NewEncoder(w).Encode(payload)
}

func (h *CommonGCSHandler) respondWithError(w http.ResponseWriter, statusCode int, message, details string) {
	h.respondWithJSON(w, statusCode, map[string]any{
		"error": map[string]any{
			"message": message,
			"details": details,
		},
	})
}
