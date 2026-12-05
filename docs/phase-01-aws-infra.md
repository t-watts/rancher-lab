# Phase 1 — AWS Infrastructure

**Status:** Complete

The objective of Phase 1 was to provision three private Rocky Linux servers on AWS using Terraform as the foundation for an RKE2 Kubernetes cluster. This project follows [Zack Brady's Rancher Effortless tutorial](https://github.com/zackbradys/rancher-effortless), using AWS EC2 instead of Harvester for the underlying infrastructure.

## Architecture

![AWS Architecture Overview](images/Rancher%20Lab%20VPC%20Peering%20Architecture.png)

Existing networking infrastructure from the [tim-lab project](https://github.com/t-watts/tim-lab) was reused to reduce duplication and cost. VPC peering provides private administrative access from the existing jump host, while a NAT instance provides outbound internet connectivity for the cluster nodes.

## Infrastructure Overview

| Component | Configuration |
| --- | --- |
| AWS region | us-east-1 |
| EC2 instances | 3 × m7i-flex.large |
| Operating system | Rocky Linux 9.9 |
| CPU and memory per node | 2 vCPUs / 8 GiB RAM |
| Storage per node | 50 GiB OS disk + 50 GiB dedicated Longhorn disk |
| Node roles | 1 control plane, 2 workers (planned) |
| Networking | Private subnets across two availability zones |
| Administrative access | SSH through existing jump host and VPC peering |

## Implementation

- Configured Terraform to discover and reuse existing AWS networking resources.
- Established VPC peering and bidirectional routing between the two VPCs.
- Refactored existing NAT route management to prevent conflicts between Terraform projects.
- Provisioned three EC2 instances with encrypted EBS volumes, IMDSv2 and no public IP addresses.
- Configured security groups to restrict SSH access and permit internal cluster communication.
- Selected Free Tier-eligible instance types to reduce lab costs.

## Validation

- Verified private SSH access and outbound internet connectivity through NAT.
- Confirmed inter-node communication across both private subnets.
- Checked server resources and attached storage, and configured Linux hostnames.
- Committed the Terraform infrastructure configuration to GitHub.

## Next Steps

Phase 2 will follow the [Rancher Effortless tutorial](https://github.com/zackbradys/rancher-effortless) to install RKE2, Helm, cert-manager, Rancher Manager, Longhorn and NeuVector on the provisioned servers.
