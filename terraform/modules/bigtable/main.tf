# Bigtable Module - Managed NoSQL database service

# Create Bigtable instance
resource "google_bigtable_instance" "instance" {
  name                = var.instance_name
  project             = var.project_id
  deletion_protection = var.deletion_protection

  cluster {
    cluster_id   = "${var.instance_name}-cluster"
    zone         = var.zone
    num_nodes    = var.num_nodes
    storage_type = var.storage_type
  }

  labels = var.labels
}

# Create Bigtable table
resource "google_bigtable_table" "table" {
  name          = var.table_name
  instance_name = google_bigtable_instance.instance.name
  project       = var.project_id

  # Define column families
  dynamic "column_family" {
    for_each = var.column_families
    content {
      family = column_family.value
    }
  }

  depends_on = [google_bigtable_instance.instance]
}
