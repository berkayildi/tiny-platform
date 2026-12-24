variable "project_id" {
  description = "Google Cloud project ID"
  type        = string
}

variable "admin_cidr" {
  description = "Your public IP as a /32, the only source allowed on SSH and the Kubernetes API"
  type        = string

  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && endswith(var.admin_cidr, "/32")
    error_message = "admin_cidr must be a single IPv4 address as a /32, for example 203.0.113.10/32."
  }
}

variable "ssh_public_key_path" {
  description = "Path to the SSH public key for ssh_user"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "name" {
  description = "Name prefix for every resource"
  type        = string
  default     = "tiny-platform"
}

variable "ssh_user" {
  description = "Admin user on the node, with sudo"
  type        = string
  default     = "ubuntu"
}

variable "machine_type" {
  description = "4 vCPU and 8 GB RAM"
  type        = string
  default     = "e2-custom-4-8192"
}

variable "region" {
  description = "Google Cloud region"
  type        = string
  default     = "europe-west1"
}

variable "zone" {
  description = "Zone in the region"
  type        = string
  default     = "europe-west1-b"

  validation {
    condition     = startswith(var.zone, "${var.region}-")
    error_message = "zone must be in the region, for example europe-west1-b in europe-west1."
  }
}

variable "disk_size_gb" {
  description = "Boot disk size in GB"
  type        = number
  default     = 40
}

variable "image" {
  description = "OS image"
  type        = string
  default     = "ubuntu-os-cloud/ubuntu-2404-lts-amd64"
}

variable "k3s_version" {
  description = "Pinned k3s release, so a rebuild gives the same cluster"
  type        = string
  default     = "v1.36.8+k3s1"
}
