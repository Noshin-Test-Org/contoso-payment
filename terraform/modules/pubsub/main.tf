# Pub/Sub Module
terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.30"
    }
  }
}

# Pub/Sub Topic
resource "google_pubsub_topic" "topic" {
  name    = var.topic_name
  project = var.project_id

  # Message retention settings
  message_retention_duration = var.message_retention_duration

  # Labels
  labels = merge(var.labels, {
    app         = var.app_name
    environment = var.environment
  })
}

# Pub/Sub Subscription
resource "google_pubsub_subscription" "subscription" {
  name    = var.subscription_name
  topic   = google_pubsub_topic.topic.name
  project = var.project_id

  # Subscription settings
  ack_deadline_seconds       = var.ack_deadline_seconds
  message_retention_duration = var.message_retention_duration

  # Enable message ordering if needed
  enable_message_ordering = var.enable_message_ordering

  # Dead letter policy for failed messages
  dynamic "dead_letter_policy" {
    for_each = var.dead_letter_topic_name != "" ? [1] : []
    content {
      dead_letter_topic     = var.dead_letter_topic_name
      max_delivery_attempts = var.max_delivery_attempts
    }
  }

  # Retry policy
  retry_policy {
    minimum_backoff = var.minimum_backoff
    maximum_backoff = var.maximum_backoff
  }

  # Labels
  labels = merge(var.labels, {
    app         = var.app_name
    environment = var.environment
  })
}

# IAM binding to allow the app service account to publish messages
resource "google_pubsub_topic_iam_member" "app_publisher" {
  topic  = google_pubsub_topic.topic.name
  role   = "roles/pubsub.publisher"
  member = "serviceAccount:${var.service_account_email}"
}

# IAM binding to allow the app service account to subscribe to messages
resource "google_pubsub_subscription_iam_member" "app_subscriber" {
  subscription = google_pubsub_subscription.subscription.name
  role         = "roles/pubsub.subscriber"
  member       = "serviceAccount:${var.service_account_email}"
}
