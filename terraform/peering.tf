# Establish private connectivity between the default VPC
# containing the jump host and the Rancher lab VPC.
resource "aws_vpc_peering_connection" "lab" {
  vpc_id      = data.aws_vpc.default.id
  peer_vpc_id = data.aws_vpc.lab.id
  auto_accept = true

  tags = {
    Name = "rancher-lab-peering"
  }
}

# Allow traffic from the jump host VPC to the lab VPC.
resource "aws_route" "jump_to_lab" {
  route_table_id            = data.aws_route_table.jump_host.id
  destination_cidr_block    = data.aws_vpc.lab.cidr_block
  vpc_peering_connection_id = aws_vpc_peering_connection.lab.id
}

# Allow return traffic from the lab private subnets
# to the VPC containing the jump host.
resource "aws_route" "lab_to_jump" {
  route_table_id            = data.aws_route_table.lab_private.id
  destination_cidr_block    = data.aws_vpc.default.cidr_block
  vpc_peering_connection_id = aws_vpc_peering_connection.lab.id
}
