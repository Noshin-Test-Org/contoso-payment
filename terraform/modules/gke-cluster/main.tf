# GKE Cluster Module
terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.30"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.29"
    }
  }
}

# GKE Cluster
resource "google_container_cluster" "cluster" {
  name     = var.cluster_name
  location = var.zone


  # Security and networking
  remove_default_node_pool = true
  initial_node_count       = 1

  networking_mode    = "VPC_NATIVE"
  logging_service    = "logging.googleapis.com/kubernetes"
  monitoring_service = "monitoring.googleapis.com/kubernetes"

  # Enable Workload Identity
  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  # Network policy
  network_policy {
    enabled = true
  }

  # IP allocation for VPC-native networking  
  ip_allocation_policy {
    # Let GKE create new secondary ranges automatically
    # cluster_secondary_range_name not specified - GKE will create new pod ranges
    # services_secondary_range_name not specified - GKE will create new service ranges
  }

  # Master authorized networks (optional - for production)
  dynamic "master_authorized_networks_config" {
    for_each = var.authorized_networks != null ? [1] : []
    content {
      dynamic "cidr_blocks" {
        for_each = var.authorized_networks
        content {
          cidr_block   = cidr_blocks.value.cidr_block
          display_name = cidr_blocks.value.display_name
        }
      }
    }
  }

  # Enable binary authorization (optional)
  binary_authorization {
    evaluation_mode = var.enable_binary_authorization ? "PROJECT_SINGLETON_POLICY_ENFORCE" : "DISABLED"
  }

  # Addons
  addons_config {
    http_load_balancing {
      disabled = false
    }

    horizontal_pod_autoscaling {
      disabled = false
    }

    network_policy_config {
      disabled = false
    }

    gcp_filestore_csi_driver_config {
      enabled = var.enable_filestore_csi
    }
  }

  # Maintenance policy
  maintenance_policy {
    daily_maintenance_window {
      start_time = var.maintenance_start_time
    }
  }

  # Resource labels
  resource_labels = var.labels

  lifecycle {
    ignore_changes = [
      # Ignore changes to node_pool since it's managed separately
      node_pool,
      initial_node_count,
    ]
  }
}

# Primary Node Pool
resource "google_container_node_pool" "primary" {
  name     = "${var.cluster_name}-primary-pool"
  location = var.zone
  cluster  = google_container_cluster.cluster.name

  depends_on = [
    google_service_account.node_pool_sa,
    google_project_iam_member.node_pool_sa_bindings
  ]

  initial_node_count = var.gke_config.node_count

  # Auto-scaling configuration
  autoscaling {
    min_node_count = var.gke_config.min_node_count
    max_node_count = var.gke_config.max_node_count
  }

  # Node configuration
  node_config {
    machine_type = var.gke_config.machine_type
    disk_size_gb = var.gke_config.disk_size_gb
    disk_type    = "pd-standard"

    # Service account and OAuth scopes
    service_account = google_service_account.node_pool_sa.email
    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform",
    ]

    # Security
    shielded_instance_config {
      enable_secure_boot          = true
      enable_integrity_monitoring = true
    }

    # Metadata
    metadata = {
      disable-legacy-endpoints = "true"
    }

    # Labels and taints
    labels = merge(var.labels, {
      node-pool = "primary"
    })

    # Workload Identity
    workload_metadata_config {
      mode = "GKE_METADATA"
    }

    # Network tags for firewall rules
    tags = ["gke-node", "${var.cluster_name}-node"]
  }

  # Node management
  management {
    auto_repair  = var.gke_config.auto_repair
    auto_upgrade = var.gke_config.auto_upgrade
  }

  # Upgrade settings
  upgrade_settings {
    max_surge       = 1
    max_unavailable = 0
  }

  lifecycle {
    create_before_destroy = true
  }
}

# Service account for node pool
resource "google_service_account" "node_pool_sa" {
  account_id   = "${substr(replace(var.cluster_name, "-cluster", ""), 0, 20)}-nodes"
  display_name = "Node Pool Service Account for ${var.cluster_name}"
  description  = "Service account for GKE node pool ${var.cluster_name}"

}

# IAM bindings for node pool service account
resource "google_project_iam_member" "node_pool_sa_bindings" {
  for_each = toset([
    "roles/logging.logWriter",
    "roles/monitoring.metricWriter",
    "roles/monitoring.viewer",
    "roles/stackdriver.resourceMetadata.writer",
    "roles/artifactregistry.reader"
  ])

  project = var.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.node_pool_sa.email}"

  depends_on = [
    google_service_account.node_pool_sa
  ]
}
