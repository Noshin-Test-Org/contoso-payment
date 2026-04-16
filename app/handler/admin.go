package handler

import (
	"context"
	"encoding/json"
	"net/http"
	"time"

	"contoso-payment/logging"
	"contoso-payment/service"
)

// AdminHandler handles admin/operations HTTP requests
type AdminHandler struct {
	reconciliationMonitor *service.K8sReconciliationMonitor
}

// NewAdminHandler creates a new admin handler
func NewAdminHandler(monitor *service.K8sReconciliationMonitor) *AdminHandler {
	return &AdminHandler{
		reconciliationMonitor: monitor,
	}
}

// GetReconciliationStatus returns the current status of the reconciliation CronJob
func (h *AdminHandler) GetReconciliationStatus(w http.ResponseWriter, r *http.Request) {
	if h.reconciliationMonitor == nil {
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusServiceUnavailable)
		_ = json.NewEncoder(w).Encode(map[string]any{
			"error": map[string]string{
				"message": "Reconciliation monitor not available",
				"details": "Not running in a Kubernetes cluster or monitor initialization failed",
			},
		})
		return
	}

	ctx, cancel := context.WithTimeout(r.Context(), 10*time.Second)
	defer cancel()

	status, err := h.reconciliationMonitor.GetStatus(ctx)
	if err != nil {
		logging.ErrorWithDetails("admin", "Failed to get reconciliation status", err.Error(), nil)
		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(http.StatusInternalServerError)
		_ = json.NewEncoder(w).Encode(map[string]any{
			"error": map[string]string{
				"message": "Failed to get reconciliation status",
				"details": err.Error(),
			},
		})
		return
	}

	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusOK)
	_ = json.NewEncoder(w).Encode(status)
}
