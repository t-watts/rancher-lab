# AWS region for the Rancher lab.
variable "aws_region" {
  description = "AWS region where resources will be deployed."
  type        = string
  default     = "us-east-1"
}

# EC2 instance type for RKE2 cluster nodes.
variable "instance_type" {
  description = "EC2 instance type for Rancher lab nodes."
  type        = string
  default     = "m7i-flex.large"
}

# Authorized SSH source for cluster administration.
variable "jump_host_cidr" {
  description = "Private CIDR of the authorized jump host."
  type        = string
}
