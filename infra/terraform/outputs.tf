output "ipv4" {
  description = "Public IPv4 of the node"
  value       = google_compute_address.node.address
}

output "ssh_target" {
  description = "SSH user and host for the node"
  value       = "${var.ssh_user}@${google_compute_address.node.address}"
}

output "instance_id" {
  description = "Unique ID of the VM, changes when the node is replaced"
  value       = google_compute_instance.node.instance_id
}
