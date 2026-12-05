# Rancher Lab on AWS

A hands-on infrastructure and Kubernetes engineering lab focused on deploying and operating the Rancher ecosystem on AWS. The project uses Terraform to provision a private three-node Rocky Linux environment and will progressively explore RKE2, Rancher Manager, Longhorn and NeuVector.

The objective is to develop practical experience with infrastructure automation, self-managed Kubernetes, secure networking, distributed storage, container security and cluster resilience.

## Project status

| Phase | Scope | Status |
|---|---|---|
| 1 | AWS infrastructure, private networking and server provisioning | Complete |
| 2 | Rancher ecosystem deployment following Zack Brady's Rancher Effortless guide | In Progress |

### Phase 2 — Rancher ecosystem deployment

Following [Zack Brady's Rancher Effortless tutorial](https://github.com/zackbradys/rancher-effortless) on the three Rocky Linux servers provisioned in Phase 1.

Completed:

- Three-node RKE2 Kubernetes cluster
- Centralized kubectl and Helm administration
- Cert-manager and Rancher Manager deployment
- Private browser access through SSH SOCKS5 tunneling
- Dedicated EBS storage configuration
- Longhorn distributed storage deployment

Remaining:

- Persistent volume provisioning and replication testing
- NeuVector deployment and validation

[View Phase 2 implementation and screenshots](docs/phase-02-rancher-deployment.md)

### Potential future enhancements

After completing the tutorial, possible extensions include:

- Convert the single-control-plane topology to a highly available RKE2 cluster and test node failure and recovery.
- Automate operating system preparation and cluster installation with Ansible or cloud-init.
- Explore Longhorn replication, snapshots, backup and restore.
- Provision and manage a downstream Kubernetes cluster through Rancher Manager.
- Explore GitOps with Rancher Fleet and Harvester integration.
- Refine network security rules and add monitoring and alerting.

These are optional extensions, not additional project phases or completed milestones.

## Architecture

Three EC2 instances run in private subnets across two Availability Zones in `us-east-1`. The existing NAT instance provides outbound internet access, while VPC peering enables private administrative access from an existing jump host in the default VPC. None of the cluster nodes requires a public IP address.

![AWS Architecture Overview](docs/images/Rancher%20Lab%20VPC%20Peering%20Architecture.png)

Each node uses Rocky Linux 9.9 and an `m7i-flex.large` instance with 2 vCPUs, 8 GiB RAM, an encrypted 50 GiB gp3 root disk and an additional encrypted 50 GiB gp3 disk reserved for Longhorn.

| Node | Intended role | Availability Zone |
| --- | --- | --- |
| `rke2-cp-01` | Control plane | us-east-1a |
| `rke2-wk-01` | Worker | us-east-1a |
| `rke2-wk-02` | Worker | us-east-1b |

The initial topology is not a highly available Kubernetes control plane. The node roles are planned; Kubernetes has not yet been installed.

## Technology stack

- **AWS:** EC2, VPC, VPC peering, security groups, NAT instance and EBS.
- **Infrastructure as code:** Terraform and the AWS provider.
- **Operating system:** Rocky Linux 9.
- **Planned platform:** RKE2, Helm, cert-manager, Rancher Manager, Longhorn and NeuVector.

## Deployment prerequisites

This repository reuses networking from the separate [AWS infrastructure lab](https://github.com/t-watts/tim-lab). It is not a standalone VPC deployment.

- AWS CLI credentials and permission to manage the required resources in `us-east-1`.
- Terraform 1.5 or later and an existing jump host in the default VPC.
- Existing lab VPC and private subnets tagged `tim-lab-vpc`, `tim-lab-private-1` and `tim-lab-private-2`.
- Existing private route table tagged `tim-lab-private-rt`, with a functional NAT route managed separately from the route table resource.
- An existing SSH key on the jump host. The current Terraform configuration reads `~/.ssh/id_ed25519.pub`; adjust this path if using a different key.
- Access to the selected Rocky Linux AMI and sufficient AWS account credits or billing capacity.

## Deploy the infrastructure

```bash
git clone https://github.com/t-watts/rancher-lab.git
cd rancher-lab/terraform
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars to set the authorized jump host CIDR.
terraform init
terraform fmt
terraform validate
terraform plan
terraform apply
terraform output node_private_ips
```

Review the plan before applying. Start the existing NAT instance if it is stopped. Do not deploy an additional peering connection if the same connection already exists outside this Terraform state.

## Security and cost considerations

- Cluster nodes have no public IP addresses; SSH is restricted to the authorized jump host CIDR.
- All nodes share a security group allowing internal cluster traffic; finer-grained rules are a future improvement.
- EBS volumes are encrypted and IMDSv2 is required.
- Terraform state, private keys, local variable files and downloaded provider binaries are excluded from version control.
- Instance sizing was adjusted to fit the account's Free Tier eligibility restrictions. Eligibility does not guarantee zero cost; compute, storage and networking can consume credits or incur charges.
- Stop unused instances to reduce compute costs. Storage charges can continue while instances are stopped. Destroy Rancher resources before tearing down the shared VPC. Destroying the nodes also deletes their configured EBS disks.

## Engineering documentation

- [Phase 1 — AWS infrastructure deployment and validation](docs/phase-01-aws-infrastructure.md)

## Acknowledgments

This project is inspired by [Rancher Effortless](https://github.com/zackbradys/rancher-effortless), created by Zack Brady. His guide provides the foundation for the planned Rancher ecosystem deployment. This lab adapts that approach to AWS and adds Terraform provisioning, private networking, troubleshooting and infrastructure validation.

Credit for the original guide belongs to Zack Brady.
