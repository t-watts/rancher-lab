# Phase 1 — AWS infrastructure deployment

**Status:** Complete — infrastructure provisioned and connectivity validated on December 5, 2026.

## 1. Objective and scope

Provision three Rocky Linux servers as the foundation for a self-managed RKE2 cluster, following the overall approach of [Rancher Effortless by Zack Brady](https://github.com/zackbradys/rancher-effortless). Rather than provisioning VMs through Harvester, this implementation uses AWS EC2 and Terraform.

Phase 1 covers infrastructure only. Kubernetes, Rancher Manager, Longhorn and NeuVector are not yet installed. The additional EBS volumes have been provisioned but not configured for Longhorn.

## 2. Design and architectural decisions

The existing [tim-lab](https://github.com/t-watts/tim-lab) project already provided a VPC, public and private subnets, internet gateway, route tables and a NAT instance. Reusing these resources avoided unnecessary duplication and provided an opportunity to build private administrative access across VPCs.

| Component | Design |
| --- | --- |
| Region | us-east-1 |
| Existing lab VPC | 10.0.0.0/16 |
| Existing jump host VPC | Default VPC, 172.31.0.0/16 |
| Public subnets | 10.0.1.0/24 (1a), 10.0.2.0/24 (1b) |
| Private subnets | 10.0.11.0/24 (1a), 10.0.12.0/24 (1b) |
| Internet egress | Existing t3.micro NAT instance in public subnet 1 |
| Administrative access | Existing jump host through VPC peering |
| Instance type | m7i-flex.large, 2 vCPU / 8 GiB per node |
| Operating system | Rocky Linux 9.9, x86_64 |
| Storage | Two encrypted 50 GiB gp3 volumes per node |
| Public IPs | Disabled on all cluster nodes |

### Network traffic paths

![AWS Architecture Overview](images/Rancher%20Lab%20VPC%20Peering%20Architecture.png)

VPC peering and NAT solve distinct problems: peering provides private access between the two VPCs, while NAT provides outbound internet connectivity. Peering is not an RKE2 requirement and does not replace a NAT device.

The initial cluster has one intended control-plane node and two intended workers across two AZs. It does not provide control-plane high availability, and the single NAT instance is an additional shared dependency. These are deliberate lab tradeoffs, not a production reference architecture.

## 3. Repository and Terraform foundation

A separate public repository, `rancher-lab`, was created to isolate the Rancher project from the existing EKS lab. Terraform maintains separate state for the Rancher resources.

| File | Responsibility |
| --- | --- |
| `versions.tf` | Terraform version and AWS provider constraints |
| `providers.tf` | Region and default Project/ManagedBy tags |
| `variables.tf` | Region, instance type and authorized jump host CIDR |
| `data.tf` | Read-only discovery of existing VPCs, subnets, route tables and Rocky Linux AMI |
| `peering.tf` | VPC peering connection and bidirectional routes |
| `security.tf` | SSH public key registration, security group and rules |
| `ec2.tf` | Three EC2 instances, disks, tags and metadata security |
| `outputs.tf` | Instance IDs and private IP addresses |
| `terraform.tfvars.example` | Example local configuration |
| `.terraform.lock.hcl` | Selected AWS provider version and checksums |

Terraform was initialized and validated:

```bash
terraform init
terraform fmt
terraform validate
terraform plan
```

A local shell alias, `tf`, was used during development to run formatting, validation and planning. It is not required by the repository.

The AWS provider selected in the recorded deployment was version 6.75.0, with a `~> 6.0` constraint. The lock file is tracked for reproducibility. Local Terraform state and variable files are not tracked.

## 4. Discover and validate existing networking

Read-only AWS CLI queries were used to inventory subnets, EC2 instances, VPCs and route tables before adding resources.

```bash
aws ec2 describe-subnets --region us-east-1 --output table
aws ec2 describe-vpcs --region us-east-1 --output table
aws ec2 describe-route-tables --region us-east-1 --output json
```

### NAT verification

The existing NAT instance was stopped initially. It was started and checked for the following:

- Instance state: running.
- Public IPv4 address: assigned.
- Source/destination check: disabled, permitting packet forwarding.
- Public route table: default route to the internet gateway.
- Private route table: default route to the NAT instance network interface.
- Both private subnets associated with the same private route table.

The existing routes were active. No additional NAT infrastructure was provisioned.

### Terraform discovery troubleshooting

The first `terraform plan` failed on two data sources despite `terraform validate` succeeding:

| Error | Root cause | Resolution |
| --- | --- | --- |
| `no matching EC2 VPC found` | Incorrect assumed Name tag (`tim-lab`) | Changed lookup to actual tag `tim-lab-vpc`. |
| `no matching Route Table found` | Jump host subnet implicitly used the default VPC main route table | Looked up the main route table using `association.main = true`. |

After correcting the lookups, all six original infrastructure data sources resolved successfully and the plan reported no changes.

**Lesson:** Terraform validation verifies configuration structure; planning also evaluates data sources and detects real infrastructure discrepancies.

## 5. Refactor shared route management

Before adding peering routes, the existing `tim-lab` code was inspected. Its private route table defined the NAT route inline. Mixing inline route management with a standalone `aws_route` in another project can cause conflicting ownership and removal of routes on subsequent applies.

The existing EKS project first produced a plan with five resources to add. Inspection showed all five were EKS resources previously removed during lab testing, unrelated to the networking change. The EKS flag was overridden temporarily to establish a clean baseline:

```bash
terraform plan -var="enable_eks=false"
```

The original state was backed up outside the repository with restricted permissions:

```bash
(umask 077; terraform state pull > ~/tim-lab-state-backup.tfstate)
```

The inline private NAT route was removed from `aws_route_table.private` in `tim-lab/terraform/nat.tf` and replaced by a standalone resource:

```hcl
resource "aws_route" "private_nat" {
  route_table_id         = aws_route_table.private.id
  destination_cidr_block = "0.0.0.0/0"
  network_interface_id   = aws_instance.nat.primary_network_interface_id
}
```

Both subnet associations remained unchanged. The existing route was imported rather than recreated:

```bash
# Run in the original tim-lab Terraform directory.
terraform import -var="enable_eks=false" \
  aws_route.private_nat '<private-route-table-id>_0.0.0.0/0'
terraform fmt
terraform validate
terraform plan -var="enable_eks=false"
```

The import succeeded and the resulting plan reported:

```text
No changes. Your infrastructure matches the configuration.
```

This confirmed that the migration changed Terraform's representation of the route without requiring live networking changes. The public route table did not need refactoring because no peering routes were added to it.

## 6. Establish private connectivity through VPC peering

The jump host was discovered in the default VPC rather than the lab VPC. No existing peering connections were present. Three Terraform resources were added in `peering.tf`:

| Resource | Function |
| --- | --- |
| `aws_vpc_peering_connection.lab` | Establish and accept same-account VPC peering |
| `aws_route.jump_to_lab` | Route lab VPC traffic from the default VPC main route table |
| `aws_route.lab_to_jump` | Route return traffic from the lab private route table |

The plan showed `3 to add, 0 to change, 0 to destroy`. Following deployment, the AWS CLI confirmed that `rancher-lab-peering` was active.

```bash
aws ec2 describe-vpc-peering-connections \
  --region us-east-1 \
  --query 'VpcPeeringConnections[].{Name:Tags[?Key==`Name`]|[0].Value,Status:Status.Code}' \
  --output table
```

Peering does not grant access by itself. The return routes and security group rules were also necessary. Functional SSH tests later confirmed the complete path.

## 7. Select operating system and instance sizing

Rocky Linux 9 was chosen to remain close to the original guide's Rocky Linux environment. Available x86_64 images were queried from publisher account `792107900819`. The latest matching Rocky Linux 9.9 AMI in the recorded deployment was selected using an `aws_ami` data source.

The original plan used `m6a.xlarge` (4 vCPU, 16 GiB per node). AWS rejected all three EC2 launch requests with:

```text
InvalidParameterCombination: The specified instance type is not eligible for Free Tier.
```

The first apply partially succeeded: the key registration, security group and rules were created, while the three instance launches failed. A subsequent plan reported only three resources to add. This avoided destroying and recreating successful resources.

Eligible instance types were queried directly:

```bash
aws ec2 describe-instance-types \
  --region us-east-1 \
  --filters 'Name=free-tier-eligible,Values=true' \
  --query 'InstanceTypes[].{Type:InstanceType,vCPU:VCpuInfo.DefaultVCpus,RAMMiB:MemoryInfo.SizeInMiB}' \
  --output table
```

`m7i-flex.large` was confirmed eligible and provided the largest memory capacity among the returned options (8 GiB). The `instance_type` variable was changed and Terraform successfully provisioned all three nodes on retry.

| Capacity | Initial proposal | Deployed lab |
| --- | --- | --- |
| Instance type | m6a.xlarge | m7i-flex.large |
| Total vCPUs | 12 | 6 |
| Total nominal RAM | 48 GiB | 24 GiB |
| Total provisioned EBS | 300 GiB | 300 GiB |

The reduced compute capacity is a lab constraint. Resource utilization will need monitoring when the full Rancher stack is installed. Free Tier eligibility is not a guarantee of zero cost.

## 8. SSH and security configuration

Existing AWS key registrations (`AmazonNix` and `Instance1PEM`) were compared against the jump host's existing RSA public key; the comparison found no match. Instead of generating another key, the existing Ed25519 public key was registered in AWS as `rancher-lab` using Terraform. No new private key was created.

The private key remains on the jump host. Terraform reads only the public key from `~/.ssh/id_ed25519.pub`.

Security group design:

| Direction | Source/destination | Protocol | Purpose |
| --- | --- | --- | --- |
| Inbound | Authorized jump host /32 | TCP 22 | Administrative SSH |
| Inbound | Same security group | All | Internal node communication |
| Outbound | 0.0.0.0/0 | All | Internet egress and required communication |

The authorized jump host CIDR was later moved into a Terraform variable and supplied via a local, ignored `terraform.tfvars` file. The example file documents how to set the value.

All EC2 instances have public IP assignment disabled, encrypted EBS disks and required IMDSv2 tokens. The broad intra-cluster and egress rules simplify initial lab deployment; they are not a least-privilege production firewall policy.

## 9. Provision servers and storage

A Terraform `locals` map defines the node names, intended roles and subnet placement. A single `aws_instance` resource with `for_each` provisions the three servers. Each instance includes:

- 50 GiB encrypted gp3 operating system disk.
- 50 GiB encrypted gp3 additional disk reserved for Longhorn.
- Automatic disk deletion on instance termination.
- Private addressing, a shared security group and the registered SSH key.
- Project and role tags.

The deployed nodes are:

| Hostname | Intended role | Private subnet |
| --- | --- | --- |
| rke2-cp-01 | Control plane | 10.0.11.0/24 |
| rke2-wk-01 | Worker | 10.0.11.0/24 |
| rke2-wk-02 | Worker | 10.0.12.0/24 |

Retrieve actual instance addresses using the Terraform outputs instead of hardcoding deployment-specific IPs in documentation:

```bash
terraform output node_private_ips
terraform output node_instance_ids
```

## 10. Functional validation

SSH was tested from the existing jump host using the `rocky` account and the existing Ed25519 private key:

```bash
ssh -i ~/.ssh/id_ed25519 rocky@<node-private-ip>
```

Server inventory commands:

```bash
cat /etc/os-release
hostname
free -h
nproc
lsblk
```

Outbound connectivity checks:

```bash
curl -I --connect-timeout 10 https://github.com
curl -s --connect-timeout 10 https://checkip.amazonaws.com
```

The control plane returned HTTP 200, confirming successful outbound HTTPS. The observed public egress IP matched the NAT instance. Worker 1 also returned the NAT public IP. Inter-node pings from the control plane to the same-subnet and cross-subnet worker nodes passed.

Linux hostnames were configured manually on the corresponding servers:

```bash
sudo hostnamectl set-hostname rke2-cp-01  # Control plane only
sudo hostnamectl set-hostname rke2-wk-01  # Worker 1 only
sudo hostnamectl set-hostname rke2-wk-02  # Worker 2 only
```

### Recorded validation results

| Check | Result |
| --- | --- |
| VPC peering status | Active |
| Private SSH access | Successful |
| Control-plane Rocky Linux version | 9.9 (Blue Onyx) |
| Control-plane and Worker 1 CPU | 2 vCPU each |
| Control-plane and Worker 1 usable memory | Approximately 7.3 GiB each |
| Control-plane and Worker 1 swap | Disabled |
| Control-plane and Worker 1 disk inventory | Two 50 GiB devices each |
| Control-plane outbound HTTPS | HTTP 200 |
| NAT public egress IP comparison | Passed |
| Same-subnet ICMP connectivity | Passed |
| Cross-subnet ICMP connectivity | Passed |
| Worker 2 verification and hostname configuration | Completion reported |

The additional EBS disks were left unformatted. NVMe enumeration can change, so device identity must be verified before any future formatting. Ping tests verify basic reachability, not all Kubernetes application ports. No Kubernetes workloads were tested during this phase.

## 11. Version control and reproducibility

Before the initial commit, the staging area was reviewed to exclude state, private keys, `.tfvars` files and provider binaries. Eleven infrastructure files were staged, including the provider lock file. An accidentally created local file was removed.

The initial commit described the private three-node architecture, reuse of the existing VPC and NAT, peering, security controls, dedicated storage and network validation.

The first push prompted for HTTPS credentials because the repository had originally been cloned over HTTPS. Existing GitHub SSH authentication was verified and the remote was changed to SSH:

```bash
ssh -T git@github.com
git remote set-url origin git@github.com:t-watts/rancher-lab.git
git push -u origin main
```

The push was reported successful. No new SSH key was needed.

## 12. Lessons learned

- Reusing infrastructure reduces duplication but creates cross-project dependencies. Resource ownership must be explicit, especially for routes shared between Terraform states.
- A clean validation result is not proof that AWS API calls or data source lookups will succeed.
- A failed Terraform apply can leave successfully created resources in state. Re-plan before retrying rather than blindly destroying everything.
- VPC peering, NAT and security groups solve separate connectivity and access-control problems.
- Parameterized instance sizing makes it straightforward to adapt to AWS account restrictions.
- Private nodes can be managed without public addresses while retaining outbound package and image access.
- Manually configured hostnames are not yet encoded in Terraform or automated provisioning; a future redeployment will need to repeat that step.

## 13. Operational considerations and next phase

When the lab is idle, stopping instances reduces compute consumption, but EBS and other retained infrastructure may continue to incur costs. The existing NAT instance may also be stopped when it is not needed by any other project. Preserve the jump host if it is needed for administration.

Review a destruction plan before removing resources. Rancher resources and peering routes must be removed before destroying the shared lab VPC. The configured EC2 disks are deleted on termination; back up anything needed before destroying the nodes.

Phase 2 will follow [Zack Brady’s Rancher Effortless tutorial](https://github.com/zackbradys/rancher-effortless) on the three provisioned Rocky Linux servers. This includes RKE2, Helm, cert-manager, Rancher Manager, Longhorn and NeuVector. Component compatibility will be verified before installation, and AWS-specific adaptations will be documented as needed. Optional future enhancements, such as high availability, resilience testing and additional automation, are listed in the [project README](../README.md).

## References and attribution

- [Rancher Effortless — Zack Brady](https://github.com/zackbradys/rancher-effortless)
- [Existing AWS infrastructure lab](https://github.com/t-watts/tim-lab)
- [RKE2 installation requirements](https://docs.rke2.io/install/requirements)
- [Terraform AWS route table resource](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table)
