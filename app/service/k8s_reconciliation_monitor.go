package service

import (
	"context"
	"fmt"
	"sort"
	"time"

	metav1 "k8s.io/apimachinery/pkg/apis/meta/v1"
	"k8s.io/client-go/kubernetes"
	"k8s.io/client-go/rest"

	"contoso-payment/logging"
)

// ReconciliationStatus represents the current state of the reconciliation CronJob
type ReconciliationStatus struct {
	CronJobName      string    `json:"cronjob_name"`
	Schedule         string    `json:"schedule"`
	LastRun          string    `json:"last_run,omitempty"`
	LastSuccessfulRun string   `json:"last_successful_run,omitempty"`
	RecentRuns       []RunInfo `json:"recent_runs"`
}

// RunInfo represents a single reconciliation Job run
type RunInfo struct {
	JobName   string `json:"job_name"`
	Started   string `json:"started,omitempty"`
	Completed string `json:"completed,omitempty"`
	Status    string `json:"status"`
	PodName   string `json:"pod_name,omitempty"`
	PodPhase  string `json:"pod_phase,omitempty"`
}

// K8sReconciliationMonitor queries the K8s API for CronJob/Job/Pod status
type K8sReconciliationMonitor struct {
	clientset   kubernetes.Interface
	namespace   string
	cronJobName string
}

// NewK8sReconciliationMonitor creates a monitor using in-cluster credentials.
// Returns (nil, err) when not running inside a cluster so callers can degrade gracefully.
func NewK8sReconciliationMonitor(namespace, cronJobName string) (*K8sReconciliationMonitor, error) {
	cfg, err := rest.InClusterConfig()
	if err != nil {
		return nil, fmt.Errorf("not running in cluster: %w", err)
	}

	clientset, err := kubernetes.NewForConfig(cfg)
	if err != nil {
		return nil, fmt.Errorf("failed to create kubernetes client: %w", err)
	}

	logging.Info("k8s_monitor", "K8s reconciliation monitor initialized", map[string]any{
		"namespace":    namespace,
		"cronjob_name": cronJobName,
	})

	return &K8sReconciliationMonitor{
		clientset:   clientset,
		namespace:   namespace,
		cronJobName: cronJobName,
	}, nil
}

// GetStatus returns the current reconciliation CronJob status and recent runs
func (m *K8sReconciliationMonitor) GetStatus(ctx context.Context) (*ReconciliationStatus, error) {
	cronJob, err := m.clientset.BatchV1().CronJobs(m.namespace).Get(ctx, m.cronJobName, metav1.GetOptions{})
	if err != nil {
		return nil, fmt.Errorf("failed to get cronjob %s: %w", m.cronJobName, err)
	}

	status := &ReconciliationStatus{
		CronJobName: m.cronJobName,
		Schedule:    cronJob.Spec.Schedule,
	}

	if cronJob.Status.LastScheduleTime != nil {
		status.LastRun = cronJob.Status.LastScheduleTime.Format(time.RFC3339)
	}
	if cronJob.Status.LastSuccessfulTime != nil {
		status.LastSuccessfulRun = cronJob.Status.LastSuccessfulTime.Format(time.RFC3339)
	}

	labelSelector := fmt.Sprintf("app=%s", m.cronJobName)
	jobs, err := m.clientset.BatchV1().Jobs(m.namespace).List(ctx, metav1.ListOptions{
		LabelSelector: labelSelector,
	})
	if err != nil {
		return nil, fmt.Errorf("failed to list jobs: %w", err)
	}

	for _, job := range jobs.Items {
		run := RunInfo{
			JobName: job.Name,
		}

		if job.Status.StartTime != nil {
			run.Started = job.Status.StartTime.Format(time.RFC3339)
		}
		if job.Status.CompletionTime != nil {
			run.Completed = job.Status.CompletionTime.Format(time.RFC3339)
		}

		switch {
		case job.Status.Succeeded > 0:
			run.Status = "succeeded"
		case job.Status.Failed > 0:
			run.Status = "failed"
		case job.Status.Active > 0:
			run.Status = "running"
		default:
			run.Status = "unknown"
		}

		pods, err := m.clientset.CoreV1().Pods(m.namespace).List(ctx, metav1.ListOptions{
			LabelSelector: fmt.Sprintf("job-name=%s", job.Name),
		})
		if err == nil && len(pods.Items) > 0 {
			pod := pods.Items[0]
			run.PodName = pod.Name
			run.PodPhase = string(pod.Status.Phase)
		}

		status.RecentRuns = append(status.RecentRuns, run)
	}

	sort.Slice(status.RecentRuns, func(i, j int) bool {
		return status.RecentRuns[i].Started > status.RecentRuns[j].Started
	})
	if len(status.RecentRuns) > 5 {
		status.RecentRuns = status.RecentRuns[:5]
	}

	return status, nil
}
