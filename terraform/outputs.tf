# Display the private IP address of each cluster node.
output "node_private_ips" {
  description = "Private IP addresses of the RKE2 nodes"

  value = {
    for name, instance in aws_instance.rancher :
    name => instance.private_ip
  }
}

# Display the EC2 instance IDs.
output "node_instance_ids" {
  description = "EC2 instance IDs of the RKE2 nodes"

  value = {
    for name, instance in aws_instance.rancher :
    name => instance.id
  }
}
