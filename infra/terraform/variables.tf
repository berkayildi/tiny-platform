variable "hcloud_token" {
  description = "Hetzner Cloud API token, read from TF_VAR_hcloud_token"
  type        = string
  sensitive   = true
}

variable "admin_cidr" {
  description = "Your public IP as a /32, the only source allowed on SSH and the Kubernetes API"
  type        = string

  validation {
    condition     = can(cidrhost(var.admin_cidr, 0))
    error_message = "admin_cidr must be a CIDR, for example 203.0.113.10/32."
  }
}

variable "ssh_public_key_path" {
  description = "Path to the SSH public key for the root user"
  type        = string
  default     = "~/.ssh/id_ed25519.pub"
}

variable "name" {
  description = "Name prefix for every resource"
  type        = string
  default     = "tiny-platform"
}

variable "server_type" {
  description = "4 vCPU and 8 GB RAM. Check the current list with `hcloud server-type list`"
  type        = string
  default     = "cx33"
}

variable "location" {
  description = "Hetzner location"
  type        = string
  default     = "nbg1"
}

variable "image" {
  description = "OS image"
  type        = string
  default     = "ubuntu-24.04"
}

variable "k3s_version" {
  description = "Pinned k3s release, so a rebuild gives the same cluster"
  type        = string
  default     = "v1.33.5+k3s1"
}
