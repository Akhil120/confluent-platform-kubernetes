# Storage Configuration: Local Development vs Production

This document explains the differences between storage configuration in local Docker Desktop environments and production Kubernetes clusters.

## Table of Contents

- [Quick Summary](#quick-summary)
- [Local Development (Docker Desktop)](#local-development-docker-desktop)
- [Production Environments](#production-environments)
- [Why the Difference?](#why-the-difference)
- [Migration Path](#migration-path)
- [Storage Class Comparison](#storage-class-comparison)

---

## Quick Summary

| Aspect | Docker Desktop (Local) | Production (Cloud/On-Prem) |
|--------|------------------------|----------------------------|
| **Storage Type** | Local hostPath volumes | Cloud storage (EBS, Azure Disk, etc.) |
| **Provisioning** | Static (manual PV creation) | Dynamic (automatic PV creation) |
| **Directory Creation** | Manual via script | Automatic by provisioner |
| **Persistence** | Lost on Docker restart | Persistent across node restarts |
| **Performance** | Local disk speed | Network-attached storage |
| **Setup Complexity** | Manual intervention required | Fully automated |
| **Recommended For** | Development, testing, learning | Staging, production workloads |

---

## Local Development (Docker Desktop)

### Architecture

Docker Desktop Kubernetes runs a single-node cluster inside a VM. Storage is provided via the VM's filesystem.

### Storage Configuration

```yaml
apiVersion: v1
kind: PersistentVolume
metadata:
  name: kafka-data-0
spec:
  capacity:
    storage: 10Gi
  volumeMode: Filesystem
  accessModes:
    - ReadWriteOnce
  persistentVolumeReclaimPolicy: Retain
  storageClassName: kafka-local-storage
  local:
    path: /tmp/kafka-data-0        # Path inside Docker Desktop VM
  nodeAffinity:
    required:
      nodeSelectorTerms:
      - matchExpressions:
        - key: kubernetes.io/hostname
          operator: In
          values:
          - docker-desktop            # Single node
```

### Key Characteristics

1. **Manual Directory Creation Required**
   - Directories must exist before PVs can mount
   - Directories don't survive Docker Desktop restarts
   - Must run `scripts/setup-pv-directories.sh` after each restart

2. **Static Provisioning**
   - PVs are pre-created with specific paths
   - PVCs bind to pre-created PVs
   - No dynamic provisioning available

3. **Local Storage Only**
   - Uses Docker Desktop VM filesystem
   - Paths like `/tmp/kafka-data-0` are inside the VM
   - Not accessible from host macOS/Windows filesystem

### Setup Commands

```bash
# Create PV directories (required after Docker Desktop restart)
cd scripts
./setup-pv-directories.sh

# Or manually:
docker run --rm --privileged --pid=host alpine:latest \
  nsenter -t 1 -m -u -n -i -- sh -c \
  'mkdir -p /tmp/kafka-data-0 /tmp/kafka-data-1 /tmp/kafka-data-2 && \
   chmod -R 777 /tmp/kafka-data-0 /tmp/kafka-data-1 /tmp/kafka-data-2'

# Apply static PVs
kubectl apply -f manifests/static-pvs.yaml
kubectl apply -f manifests/static-pvcs.yaml
```

### Limitations

- ❌ Directories lost on Docker Desktop restart
- ❌ Manual intervention required for setup
- ❌ Single node (no redundancy)
- ❌ Not suitable for production workloads
- ✅ Good for development and testing

---

## Production Environments

### Architecture

Production Kubernetes clusters typically run on cloud providers (AWS, Azure, GCP) or on-premises infrastructure with distributed storage systems.

### Storage Configuration

#### AWS EKS with EBS

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: kafka-storage
provisioner: ebs.csi.aws.com          # AWS EBS CSI driver
parameters:
  type: gp3                            # GP3 SSD
  iops: "3000"                         # Provisioned IOPS
  throughput: "125"                    # MB/s
  encrypted: "true"                    # Encryption at rest
volumeBindingMode: WaitForFirstConsumer
reclaimPolicy: Retain
allowVolumeExpansion: true
---
# No need to manually create PVs - they're created automatically!
# Just reference the StorageClass in your Kafka CR:
apiVersion: platform.confluent.io/v1beta1
kind: Kafka
metadata:
  name: kafka
  namespace: confluent
spec:
  replicas: 3
  dataVolumeCapacity: 100Gi            # Size per broker
  storageClass:
    name: kafka-storage                 # References StorageClass
```

#### Azure AKS with Azure Disk

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: kafka-storage
provisioner: disk.csi.azure.com        # Azure Disk CSI driver
parameters:
  storageaccounttype: Premium_LRS      # Premium SSD
  kind: Managed
  cachingMode: ReadOnly
reclaimPolicy: Retain
volumeBindingMode: WaitForFirstConsumer
allowVolumeExpansion: true
```

#### GCP GKE with Persistent Disk

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: kafka-storage
provisioner: pd.csi.storage.gke.io     # GCE PD CSI driver
parameters:
  type: pd-ssd                          # SSD Persistent Disk
  replication-type: regional-pd         # Regional replication
volumeBindingMode: WaitForFirstConsumer
reclaimPolicy: Retain
allowVolumeExpansion: true
```

#### On-Premises with Ceph

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: kafka-storage
provisioner: rook-ceph.rbd.csi.ceph.com
parameters:
  clusterID: rook-ceph
  pool: kafka-pool
  imageFormat: "2"
  imageFeatures: layering
reclaimPolicy: Retain
volumeBindingMode: WaitForFirstConsumer
allowVolumeExpansion: true
```

### Key Characteristics

1. **Dynamic Provisioning**
   - PVs are created automatically when PVCs are created
   - No manual PV creation or directory setup needed
   - Storage provisioner handles all lifecycle management

2. **Persistent Storage**
   - Survives node restarts, pod rescheduling, cluster upgrades
   - Data is stored on network-attached storage or distributed systems
   - Automatically reattaches to pods on different nodes

3. **Production Features**
   - Encryption at rest
   - Snapshots and backups
   - Volume expansion without downtime
   - Replication and redundancy
   - Performance guarantees (IOPS, throughput)

### Setup Commands

```bash
# 1. Create StorageClass (one-time setup)
kubectl apply -f - <<EOF
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: kafka-storage
provisioner: ebs.csi.aws.com           # Use appropriate provisioner
parameters:
  type: gp3
  iops: "3000"
  encrypted: "true"
reclaimPolicy: Retain
volumeBindingMode: WaitForFirstConsumer
allowVolumeExpansion: true
EOF

# 2. Update Kafka CR to use the StorageClass
# Edit manifests/confluent-platform.yaml:
#   spec:
#     storageClass:
#       name: kafka-storage
#     dataVolumeCapacity: 100Gi

# 3. Deploy Confluent Platform
kubectl apply -f manifests/confluent-platform.yaml

# That's it! PVs are created automatically.
# No manual directory creation needed.
```

### Advantages

- ✅ Fully automated storage provisioning
- ✅ No manual intervention required
- ✅ Survives node restarts and cluster operations
- ✅ Encryption, snapshots, backups available
- ✅ Volume expansion supported
- ✅ Multi-zone replication possible
- ✅ Production-grade reliability

---

## Why the Difference?

### Docker Desktop Limitations

1. **Single-Node VM Architecture**
   - Docker Desktop runs Kubernetes in a Linux VM
   - The VM filesystem is ephemeral (reset on restart)
   - No dynamic storage provisioner is pre-configured

2. **Simplified Environment**
   - Designed for development, not production
   - Minimal resource overhead
   - No complex storage backends needed

3. **Local Testing Focus**
   - Allows testing Kafka deployment locally
   - Faster iteration without cloud costs
   - Good enough for development workflows

### Production Requirements

1. **High Availability**
   - Multi-node clusters with redundancy
   - Storage must survive node failures
   - Data must be accessible from any node

2. **Data Durability**
   - Data persists across restarts, upgrades, failures
   - Automated backups and snapshots
   - Disaster recovery capabilities

3. **Performance & Scalability**
   - Predictable IOPS and throughput
   - Ability to scale storage independently
   - Support for large datasets (TBs)

4. **Enterprise Features**
   - Encryption at rest and in transit
   - Access control and auditing
   - Integration with cloud IAM systems

---

## Migration Path

### From Docker Desktop to Production

When moving from local development to production:

1. **Update StorageClass**
   ```yaml
   # Remove static PV/PVC manifests
   # Replace with dynamic StorageClass

   # Before (Docker Desktop):
   storageClassName: kafka-local-storage

   # After (Production):
   storageClassName: kafka-storage      # Cloud provisioner
   ```

2. **Update Kafka CR**
   ```yaml
   apiVersion: platform.confluent.io/v1beta1
   kind: Kafka
   spec:
     storageClass:
       name: kafka-storage              # Reference cloud StorageClass
     dataVolumeCapacity: 100Gi          # Increase from 10Gi to 100Gi+
   ```

3. **Remove Manual Steps**
   - No need for `setup-pv-directories.sh`
   - No need for static PV/PVC manifests
   - Storage is created automatically

4. **Enable Production Features**
   ```yaml
   # StorageClass with production features
   parameters:
     type: gp3                          # High-performance storage
     iops: "3000"                       # Guaranteed IOPS
     encrypted: "true"                  # Encryption at rest
   ```

### Testing Before Production

1. **Create a staging cluster** with cloud storage
2. **Deploy Confluent Platform** using dynamic provisioning
3. **Test data persistence** by deleting and recreating pods
4. **Test disaster recovery** with PV snapshots
5. **Validate performance** under load

---

## Storage Class Comparison

### Local Development StorageClass

```yaml
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: kafka-local-storage
provisioner: kubernetes.io/no-provisioner    # No dynamic provisioning
volumeBindingMode: WaitForFirstConsumer
reclaimPolicy: Retain
```

**Characteristics:**
- `provisioner: kubernetes.io/no-provisioner` means "no automatic PV creation"
- Requires manually creating PVs with `local` volumes
- PVs must reference existing directories on the node

### Production StorageClass Examples

| Cloud Provider | Provisioner | Best Storage Type | Recommended For |
|----------------|-------------|-------------------|-----------------|
| **AWS** | `ebs.csi.aws.com` | gp3 (general purpose SSD) | Most workloads |
| **AWS** | `ebs.csi.aws.com` | io2 (provisioned IOPS) | High-performance |
| **Azure** | `disk.csi.azure.com` | Premium_LRS (Premium SSD) | Production |
| **GCP** | `pd.csi.storage.gke.io` | pd-ssd (SSD) | Production |
| **GCP** | `pd.csi.storage.gke.io` | pd-balanced | Cost-optimized |

### On-Premises Options

| Solution | Provisioner | Use Case |
|----------|-------------|----------|
| **Ceph (Rook)** | `rook-ceph.rbd.csi.ceph.com` | Distributed storage |
| **Portworx** | `pxd.portworx.com` | Enterprise storage |
| **OpenEBS** | `openebs.io/local` | Local storage |
| **Longhorn** | `driver.longhorn.io` | Cloud-native storage |

---

## Troubleshooting

### Docker Desktop Issues

**Problem:** Pods fail with "MountVolume.NewMounter initialization failed"

**Solution:**
```bash
# Run setup script
cd scripts
./setup-pv-directories.sh

# Restart pods
kubectl delete pod kafka-0 kafka-1 kafka-2 -n confluent
```

**Problem:** Data lost after Docker Desktop restart

**Expected Behavior:** This is normal for Docker Desktop. Run `setup-pv-directories.sh` again.

### Production Issues

**Problem:** PVCs stuck in Pending state

**Check:**
```bash
# Check PVC status
kubectl get pvc -n confluent

# Describe PVC for details
kubectl describe pvc data0-kafka-0 -n confluent

# Check StorageClass exists
kubectl get storageclass

# Check CSI driver pods are running
kubectl get pods -n kube-system | grep csi
```

**Solution:**
- Ensure CSI driver is installed and running
- Verify StorageClass provisioner is correct for your cloud
- Check IAM permissions for storage provisioning

**Problem:** Cannot expand volume

**Solution:**
```bash
# Ensure StorageClass has allowVolumeExpansion: true
kubectl get storageclass kafka-storage -o yaml

# If not, update it:
kubectl patch storageclass kafka-storage -p '{"allowVolumeExpansion": true}'
```

---

## Best Practices

### Development (Docker Desktop)

1. ✅ Use the provided `setup-pv-directories.sh` script
2. ✅ Run the script after every Docker Desktop restart
3. ✅ Keep PV sizes small (10Gi) to save disk space
4. ✅ Use `Retain` policy to test data persistence scenarios
5. ✅ Test your deployment works before moving to production

### Production

1. ✅ Use dynamic provisioning with cloud storage
2. ✅ Enable encryption at rest (`encrypted: "true"`)
3. ✅ Use `Retain` reclaim policy to prevent accidental data loss
4. ✅ Enable volume expansion (`allowVolumeExpansion: true`)
5. ✅ Use high-performance storage (gp3, Premium SSD, pd-ssd)
6. ✅ Configure appropriate IOPS and throughput for your workload
7. ✅ Enable snapshots for backups
8. ✅ Monitor storage usage and set up alerts
9. ✅ Test disaster recovery procedures regularly
10. ✅ Use separate StorageClasses for different workloads

---

## Summary

| Task | Docker Desktop | Production |
|------|----------------|------------|
| **Directory Creation** | Manual (`setup-pv-directories.sh`) | Automatic |
| **PV Creation** | Manual (apply static-pvs.yaml) | Automatic |
| **PVC Creation** | Manual or via Kafka CR | Automatic via Kafka CR |
| **Storage Persistence** | Lost on restart | Always persistent |
| **Setup Complexity** | Higher (manual steps) | Lower (fully automated) |
| **Suitable For** | Development, testing | Production workloads |

**Key Takeaway:**

- **Docker Desktop** requires manual directory creation and static PV provisioning because it's a simplified single-node environment
- **Production** uses dynamic provisioning with cloud storage that handles everything automatically and provides enterprise-grade features
- The manual steps for Docker Desktop are **NOT NEEDED** in production environments

---

## Additional Resources

- [Kubernetes Storage Classes](https://kubernetes.io/docs/concepts/storage/storage-classes/)
- [AWS EBS CSI Driver](https://github.com/kubernetes-sigs/aws-ebs-csi-driver)
- [Azure Disk CSI Driver](https://github.com/kubernetes-sigs/azuredisk-csi-driver)
- [GCE PD CSI Driver](https://github.com/kubernetes-sigs/gcp-compute-persistent-disk-csi-driver)
- [Rook Ceph](https://rook.io/)
- [Confluent Storage Documentation](https://docs.confluent.io/operator/current/co-storage.html)
