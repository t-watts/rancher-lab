# Phase 2 — Rancher Ecosystem Deployment

Status: In Progress

The objective of Phase 2 is to deploy and validate the Rancher ecosystem on the private AWS infrastructure provisioned in Phase 1. This phase follows [Zack Brady's Rancher Effortless tutorial](https://github.com/zackbradys/rancher-effortless), with adaptations for AWS EC2 and private network administration.

## Technology Overview

| Component | Version |
|---|---|
| Operating System | Rocky Linux 9.9 |
| RKE2 | v1.34.13+rke2r1 |
| Helm | v3.22.1 |
| Cert-manager | v1.21.3 |
| Rancher Manager | v2.14.3 |
| Longhorn | v1.13.0 |
| NeuVector | Pending |

## RKE2 Cluster Deployment

Prepared three Rocky Linux servers for RKE2 by installing required dependencies, configuring NetworkManager, disabling swap and maintaining SELinux in enforcing mode.

Deployed a three-node Kubernetes cluster consisting of one control plane and two worker nodes.

![RKE2 cluster validation](images/Cluster-built-1.png)

## Centralized Administration

Configured the existing AWS jump host as the central administration point for the cluster.

- Installed a dedicated kubectl version compatible with the RKE2 cluster.
- Configured a separate kubeconfig to avoid conflicts with the existing EKS environment.
- Installed Helm for Kubernetes application management.
- Extended Terraform security group rules to permit Kubernetes API access on TCP 6443 exclusively from the jump host.

![Cluster administration from jump host](images/Cluster-built-from-jump-2.png)

## Rancher Manager Deployment

Installed cert-manager and Rancher Manager using Helm with explicitly pinned chart versions.

Configured Rancher to use the RKE2 NGINX Ingress controller and a Rancher-generated TLS certificate.

![Rancher deployment validation](images/rancher-deployment-validation-3.png)

### Private Browser Access

The Kubernetes nodes do not have public IP addresses. To access the Rancher UI from an external workstation, an SSH SOCKS5 tunnel was established through the existing AWS jump host.

The connection path is:

    Workstation
        |
    SSH SOCKS5 Tunnel
        |
    AWS Jump Host
        |
    VPC Peering
        |
    NGINX Ingress
        |
    Rancher Manager

Configured hostname resolution on the jump host and launched a dedicated Chrome profile using the SOCKS5 proxy.

This approach eliminated the need for a public-facing load balancer, public DNS record or additional AWS infrastructure.

The Rancher TLS certificate was successfully validated using its CA certificate and curl. Browser-level CA trust was intentionally left unconfigured on the restricted workstation.

![Rancher initial login](images/rancher-initial-login-4.png)

### Cluster Validation

Completed the initial Rancher configuration and verified that the local Kubernetes cluster was active.

![Rancher management dashboard](images/rancher-management-dashboard-5.png)

Validated the cluster's resource utilization and control plane health.

![Rancher cluster overview](images/rancher-cluster-overview-6.png)

Confirmed that all three RKE2 nodes were active and reporting resource utilization.

![Rancher cluster nodes](images/rancher-cluster-nodes-7.png)

## Longhorn Distributed Storage

Prepared the additional 50 GiB EBS volume attached to each EC2 instance during Phase 1.

- Formatted each dedicated storage volume with XFS.
- Configured persistent mounts using filesystem UUIDs in /etc/fstab.
- Mounted each volume at /var/lib/longhorn.
- Verified iSCSI dependencies, kernel modules and mount propagation.
- Configured the iscsi_tcp kernel module to load automatically after reboot.

![Dedicated Longhorn storage](images/longhorn-dedicated-storage-8.png)

Installed Longhorn using Helm with the V1 data engine and a default replica count of three.

The cluster provides 150 GiB of raw dedicated storage across three nodes. Actual usable storage is reduced by replication, filesystem overhead and storage reservations.

![Longhorn dashboard](images/longhorn-dashboard-9.png)

Verified that all three Longhorn nodes were ready and schedulable, and that Longhorn was configured as the default Kubernetes StorageClass.

![Longhorn storage nodes](images/longhorn-nodes-10.png)

### Persistent Storage Validation

Created a dedicated test namespace and deployed a 1 GiB PersistentVolumeClaim using the Longhorn StorageClass.

Verified dynamic provisioning of the PersistentVolume and its corresponding Longhorn volume through the CSI provisioner.

Deployed a BusyBox test pod with the persistent volume mounted at `/data`.

### Volume Replication

Verified that the volume was attached to rke2-wk-01 and maintained three healthy replicas distributed across the cluster:

- rke2-cp-01
- rke2-wk-01
- rke2-wk-02

![Longhorn volume replication](images/longhorn-volume-replicas-11.png)

### Data Persistence Testing

Wrote test data and a timestamp to the mounted Longhorn volume from within the BusyBox container.

![Writing persistent data](images/longhorn-write-data-12.png)

Deleted and recreated the test pod while preserving the PersistentVolumeClaim.

Verified that the original data and timestamp remained intact after the volume was reattached to the newly created pod.

![Data persistence validation](images/longhorn-data-persistence-13.png)

This test demonstrated dynamic storage provisioning, automatic volume attachment, distributed storage replication and data persistence independent of the application pod lifecycle.

### Storage Fault Tolerance and Recovery

Performed a controlled storage node outage by stopping the rke2-wk-02 EC2 instance without draining the Kubernetes node.

Longhorn detected the unavailable replica and transitioned the volume from Healthy to Degraded while maintaining an active attachment to rke2-wk-01.

![Degraded Longhorn volume](images/longhorn-degraded-volume-14.png)

Verified that the application could continue reading existing data and writing new data while operating with only two healthy replicas.

![Data access during storage node failure](images/longhorn-degraded-data-access-15.png)

Restarted the failed EC2 instance and observed Longhorn automatically recover the failed replica without manual storage intervention.

![Longhorn replica recovery](images/longhorn-replica-recovery-16.png)

Confirmed that all three Kubernetes nodes returned to Ready status, the volume returned to Healthy, and data written both before and during the outage remained intact.

![Post-recovery data validation](images/longhorn-post-recovery-validation-17.png)

This test demonstrated storage fault tolerance, continued data availability during a single storage node outage, and automatic replica recovery.

## NeuVector Deployment

Deployed NeuVector v5.7.0 using Helm chart 2.12.0.

- Single controller and vulnerability scanner.
- Enforcers on all three RKE2 nodes.
- 1 GiB Longhorn-backed PVC.
- ClusterIP management service.
- Rancher SSO integration.

Helm configuration: [values.yaml](../helm/neuvector/values.yaml)

### Deployment and Troubleshooting

| Issue | Resolution |
|---|---|
| Rancher SSO disabled | Enabled SSO in Helm values |
| PVC Multi-Attach error | Changed controller strategy to Recreate |
| Internal DNS failure | Created an internal ingress service and CoreDNS rewrite |
| Insufficient CPU for CoreDNS Helm job | Relocated Metrics Server to a worker node |

Used Stern to troubleshoot controller logs and identify the DNS resolution issue. Verified Rancher SSO access and connectivity across all three nodes.

![NeuVector nodes](images/neuvector-nodes-19.png)

### Host Vulnerability Scanning

Performed manual vulnerability scans against all three Rocky Linux nodes.

![Initial vulnerability scan](images/neuvector-node-vulnerability-scan-20.png)

Established a baseline and selected rke2-wk-02 for security patching.

![Vulnerability baseline](images/neuvector-node-scan-baseline-21.png)

### Node Maintenance and Patching

Verified Longhorn volume health, workload placement and PodDisruptionBudgets before performing node maintenance.

```bash
kubectl cordon rke2-wk-02
kubectl drain rke2-wk-02 --ignore-daemonsets --delete-emptydir-data --timeout=5m
```

NeuVector workloads successfully migrated to worker 01. Both Longhorn volumes remained operational with two healthy replicas.

![Node maintenance](images/neuvector-node-maintenance-22.png)

Applied security updates and rebooted the node.

```bash
sudo dnf upgrade --security -y
sudo reboot
```

Verified node readiness and restored scheduling.

```bash
kubectl uncordon rke2-wk-02
```

Longhorn automatically rebuilt the missing replicas, returning both volumes to a healthy state.

![Post-maintenance recovery](images/neuvector-post-maintenance-recovery-23.png)

### Post-Patch Validation

Rescanned worker 02 to validate security patching.

![Post-patch scan](images/neuvector-post-patch-scan-24.png)

Remaining kernel findings were associated with the previous installed kernel.

```bash
uname -r
rpm -q kernel
sudo grubby --default-kernel
```

Confirmed the running and default boot kernel were updated to `5.14.0-741.33.1.el9_9.x86_64`. Retained the previous kernel for rollback.

![Kernel validation](images/neuvector-kernel-validation-25.png)

### Remediation Results

| Node | Critical | High | Medium | Total |
|---|---:|---:|---:|---:|
| rke2-cp-01 | 2 | 12 | 7 | 21 |
| rke2-wk-01 | 2 | 12 | 7 | 21 |
| rke2-wk-02 (Patched) | 1 | 5 | 2 | 8 |

Worker 02 reported 61.9% fewer medium-to-critical vulnerability
findings compared with the unpatched nodes.

![Final remediation comparison](images/neuvector-node-remediation-comparison-26.png)

NeuVector remains in Discover mode. Active security policy enforcement was outside the scope of this lab.

## AWS-Specific Adaptations

- AWS EC2 and Terraform used in place of Harvester.
- Existing VPC, NAT instance and jump host reused to minimize infrastructure costs.
- Dedicated encrypted EBS volumes used for Longhorn storage.
- Private Kubernetes API and Rancher HTTPS access restricted to the jump host.
- SSH SOCKS5 tunneling used for browser access without publicly exposing Rancher.

## Lab Limitations

This environment is designed for hands-on learning rather than production use. The RKE2 cluster has a single control plane, Rancher Manager runs with a single replica, and browser-level trust of the private TLS certificate authority remains unconfigured.
