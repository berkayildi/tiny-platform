output "ipv4" {
  description = "Public IPv4 of the node"
  value       = hcloud_server.node.ipv4_address
}

output "ssh" {
  description = "SSH command for the node"
  value       = "ssh root@${hcloud_server.node.ipv4_address}"
}
