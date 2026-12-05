# Register an existing SSH public key for cluster access.
# The corresponding private key remains on the jump host.
resource "aws_key_pair" "rancher" {
  key_name   = "rancher-lab"
  public_key = file(pathexpand("~/.ssh/id_ed25519.pub"))

  tags = {
    Name = "rancher-lab"
  }
}

# Security group shared by all RKE2 cluster nodes.
resource "aws_security_group" "rancher" {
  name        = "rancher-lab-sg"
  description = "Security group for RKE2 cluster nodes"
  vpc_id      = data.aws_vpc.lab.id

  tags = {
    Name = "rancher-lab-sg"
  }
}

# Allow SSH exclusively from the existing jump host.
resource "aws_vpc_security_group_ingress_rule" "ssh" {
  security_group_id = aws_security_group.rancher.id
  description       = "SSH from jump host"
  cidr_ipv4         = var.jump_host_cidr
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
}

# Allow internal communication between cluster nodes.
resource "aws_vpc_security_group_ingress_rule" "cluster_internal" {
  security_group_id            = aws_security_group.rancher.id
  referenced_security_group_id = aws_security_group.rancher.id
  description                  = "Internal RKE2 cluster communication"
  ip_protocol                  = "-1"
}

# Allow outbound traffic through the existing NAT instance.
resource "aws_vpc_security_group_egress_rule" "outbound" {
  security_group_id = aws_security_group.rancher.id
  description       = "Allow outbound traffic"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# Allow Kubernetes API access from the administration jump host.
resource "aws_vpc_security_group_ingress_rule" "kubernetes_api" {
  security_group_id = aws_security_group.rancher.id
  description       = "Kubernetes API access from jump host"
  cidr_ipv4         = var.jump_host_cidr
  from_port         = 6443
  to_port           = 6443
  ip_protocol       = "tcp"
}

# Allow private HTTPS access to the Rancher UI
# exclusively from the administration jump host.
resource "aws_vpc_security_group_ingress_rule" "rancher_https" {
  security_group_id = aws_security_group.rancher.id
  description       = "Rancher HTTPS access from jump host"
  cidr_ipv4         = var.jump_host_cidr
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}
