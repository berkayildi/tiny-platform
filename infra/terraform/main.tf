resource "google_project_service" "compute" {
  service            = "compute.googleapis.com"
  disable_on_destroy = false
}

# A new project needs time before the Compute API accepts calls
resource "time_sleep" "compute_ready" {
  create_duration = "60s"
  depends_on      = [google_project_service.compute]
}

# The default network opens SSH to the internet, so the node gets its own
resource "google_compute_network" "main" {
  name                    = var.name
  auto_create_subnetworks = false
  depends_on              = [time_sleep.compute_ready]
}

resource "google_compute_subnetwork" "main" {
  name          = var.name
  network       = google_compute_network.main.id
  ip_cidr_range = "10.10.0.0/24"
}

resource "google_compute_firewall" "admin" {
  name          = "${var.name}-admin"
  description   = "SSH and Kubernetes API from the admin IP only"
  network       = google_compute_network.main.id
  source_ranges = [var.admin_cidr]
  target_tags   = ["${var.name}-node"]

  allow {
    protocol = "tcp"
    ports    = ["22", "6443"]
  }
}

resource "google_compute_firewall" "web" {
  name          = "${var.name}-web"
  description   = "HTTP for ACME challenges and redirects, HTTPS for the public endpoint"
  network       = google_compute_network.main.id
  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["${var.name}-node"]

  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }
}

resource "google_compute_address" "node" {
  name       = "${var.name}-node"
  depends_on = [time_sleep.compute_ready]
}

# cloud-init runs once per VM, so a change here must replace the node
resource "terraform_data" "user_data" {
  input = templatefile("${path.module}/cloud-init.yaml.tftpl", {
    k3s_version = var.k3s_version
    public_ip   = google_compute_address.node.address
  })
}

resource "google_compute_instance" "node" {
  name         = "${var.name}-node"
  machine_type = var.machine_type
  tags         = ["${var.name}-node"]

  allow_stopping_for_update = true

  boot_disk {
    initialize_params {
      image = var.image
      size  = var.disk_size_gb
      type  = "pd-balanced"
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.main.id

    access_config {
      nat_ip = google_compute_address.node.address
    }
  }

  metadata = {
    block-project-ssh-keys = "true"
    ssh-keys               = "${var.ssh_user}:${trimspace(file(pathexpand(var.ssh_public_key_path)))}"
    enable-oslogin         = "FALSE"
    user-data              = terraform_data.user_data.output
  }

  labels = {
    project = var.name
  }

  lifecycle {
    replace_triggered_by = [terraform_data.user_data]
  }
}
