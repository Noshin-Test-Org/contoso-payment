# Pub/Sub Module Outputs

output "topic_name" {
  description = "Name of the created Pub/Sub topic"
  value       = google_pubsub_topic.topic.name
}

output "topic_id" {
  description = "ID of the created Pub/Sub topic"
  value       = google_pubsub_topic.topic.id
}

output "subscription_name" {
  description = "Name of the created Pub/Sub subscription"
  value       = google_pubsub_subscription.subscription.name
}

output "subscription_id" {
  description = "ID of the created Pub/Sub subscription"
  value       = google_pubsub_subscription.subscription.id
}

output "topic_uri" {
  description = "Full URI of the Pub/Sub topic"
  value       = google_pubsub_topic.topic.id
}
