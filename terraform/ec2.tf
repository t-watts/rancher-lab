# Define the RKE2 cluster nodes and their subnet placement.
locals {
  nodes = {
    rke2-cp-01 = {
      subnet_id = data.aws_subnet.private_1.id
      role      = "control-plane"
    }
    rke2-wk-01 = {
      subnet_id = data.aws_subnet.private_1.id
      role      = "worker"
    }
    rke2-wk-02 = {
      subnet_id = data.aws_subnet.private_2.id
      role      = "worker"
    }
  }
}

# Provision Rocky Linux instances for the RKE2 cluster.
resource "aws_instance" "rancher" {
  for_each = local.nodes

  ami                         = data.aws_ami.rocky.id
  instance_type               = var.instance_type
  subnet_id                   = each.value.subnet_id
  key_name                    = aws_key_pair.rancher.key_name
  vpc_security_group_ids      = [aws_security_group.rancher.id]
  associate_public_ip_address = false

  # Configure the operating system disk.
  root_block_device {
    volume_size           = 50
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  # Dedicated storage for Longhorn.
  ebs_block_device {
    device_name           = "/dev/sdf"
    volume_size           = 50
    volume_type           = "gp3"
    encrypted             = true
    delete_on_termination = true
  }

  # Require IMDSv2 for improved instance metadata security.
  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  tags = {
    Name = each.key
    Role = each.value.role
  }
}
