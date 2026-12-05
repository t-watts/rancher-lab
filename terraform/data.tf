# Retrieve the existing lab VPC.
data "aws_vpc" "lab" {
  filter {
    name   = "tag:Name"
    values = ["tim-lab-vpc"]
  }
}

# Retrieve the default VPC containing the jump host.
data "aws_vpc" "default" {
  default = true
}

# Retrieve the first private subnet.
data "aws_subnet" "private_1" {
  vpc_id = data.aws_vpc.lab.id

  filter {
    name   = "tag:Name"
    values = ["tim-lab-private-1"]
  }
}

# Retrieve the second private subnet.
data "aws_subnet" "private_2" {
  vpc_id = data.aws_vpc.lab.id

  filter {
    name   = "tag:Name"
    values = ["tim-lab-private-2"]
  }
}

# Retrieve the existing private route table.
data "aws_route_table" "lab_private" {
  vpc_id = data.aws_vpc.lab.id

  filter {
    name   = "tag:Name"
    values = ["tim-lab-private-rt"]
  }
}

# Retrieve the main route table of the default VPC.
# The jump host subnet implicitly inherits this route table.
data "aws_route_table" "jump_host" {
  vpc_id = data.aws_vpc.default.id

  filter {
    name   = "association.main"
    values = ["true"]
  }
}

# Retrieve the official Rocky Linux 9.9 x86_64 AMI.
data "aws_ami" "rocky" {
  most_recent = true
  owners      = ["792107900819"]

  filter {
    name   = "name"
    values = ["Rocky-9-EC2-Base-9.9-*"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}
