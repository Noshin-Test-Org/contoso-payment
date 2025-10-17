# Pub/Sub Module Variables

variable "project_id" {
  description = "The GCP project ID"
  type        = string
}

variable "topic_name" {
  description = "Name of the Pub/Sub topic"
  type        = string
}

variable "subscription_name" {
  description = "Name of the Pub/Sub subscription"
  type        = string
}

variable "app_name" {
  description = "Name of the application"
  type        = string
}

variable "environment" {
  description = "Environment name (e.g., staging, production)"
  type        = string
}

variable "service_account_email" {
  description = "Email of the service account that will use Pub/Sub"
  type        = string
}

variable "message_retention_duration" {
  description = "How long to retain unacknowledged messages"
  type        = string
  default     = "604800s" # 7 days
}

variable "ack_deadline_seconds" {
  description = "The maximum time after a subscriber receives a message before the subscriber should acknowledge the message"
  type        = number
  default     = 60
}

variable "enable_message_ordering" {
  description = "Whether to enable message ordering"
  type        = bool
  default     = false
}

variable "dead_letter_topic_name" {
  description = "Name of the dead letter topic for failed messages"
  type        = string
  default     = ""
}

variable "max_delivery_attempts" {
  description = "Maximum number of delivery attempts for failed messages"
  type        = number
  default     = 5
}

variable "minimum_backoff" {
  description = "Minimum backoff duration for retries"
  type        = string
  default     = "10s"
}

variable "maximum_backoff" {
  description = "Maximum backoff duration for retries"
  type        = string
  default     = "600s"
}

variable "labels" {
  description = "Labels to apply to resources"
  type        = map(string)
  default     = {}
}
