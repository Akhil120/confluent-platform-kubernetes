# Data Persistence Solution - The Real Fix

## Executive Summary

**Key Finding**: Static provisioning with Retain policy does NOT automatically recover data after Kafka CR deletion. Manual intervention is required.

**Tested Solution**: Pre-create PVCs with `volumeName` field BEFORE deploying Kafka CR to ensure correct PV-to-PVC bindings and data persistence.

**Status**: ✅ Verified working on 2026-02-08 with Confluent Platform 7.9.0

**Want to test this yourself?** See [TESTING-DATA-PERSISTENCE.md](TESTING-DATA-PERSISTENCE.md) for a complete step-by-step testing guide that walks you through verifying data persistence.

## The Problem

**Retain policy alone is NOT enough to preserve Kafka data!**

### What Actually Happens:

1. You delete Kafka CR
2. PVCs get deleted (data0-kafka-0, data0-kafka-1, data0-kafka-2)
3. PVs are retained but enter "Released" state
4. You recreate Kafka CR
5. **NEW PVCs are created**
6. **NEW PVs are provisioned and bound**
7. **Old Released PVs are ignored**
8. **Data is lost!**

### Why This Happens:

Kubernetes PVC/PV binding works like this:
- A PVC looks for an "Available" PV
- Released PVs are NOT "Available" - they still reference their old PVC
- So new PVCs always get new PVs

## The Real Solution

**DON'T delete the Kafka CR if you want to keep data!**

Instead, use one of these approaches:

### Option 1: Don't Delete Kafka CR (Recommended)

For most operations, you don't need to delete the CR:

**Updating Configuration:**
```bash
# Just edit and apply - no deletion needed
kubectl apply -f manifests/confluent-platform.yaml
```

**Rolling Restart:**
```bash
# Use the annotation method
# Edit kafkacluster-manual-roll annotation value
kubectl apply -f manifests/confluent-platform.yaml
```

**Scaling:**
```bash
# Just change replicas and apply
kubectl apply -f manifests/confluent-platform.yaml
```

### Option 2: Delete Only Kafka Pods (Not CR)

If you need to force a restart:

```bash
# Delete pods, not the CR
kubectl delete pod kafka-0 kafka-1 kafka-2 -n confluent

# StatefulSet will recreate them with same PVCs
```

### Option 3: Pause Reconciliation (For Major Changes)

```bash
# Add annotation to prevent CFK from reconciling
kubectl annotate kafka kafka platform.confluent.io/block-reconcile="true" -n confluent

# Make your changes...

# Resume reconciliation
kubectl annotate kafka kafka platform.confluent.io/block-reconcile- -n confluent
```

### Option 4: Manual PV Rebinding (Advanced - For Recovery) - ✅ TESTED AND WORKS!

If you've already deleted the CR and want to recover data:

1. **Identify the PVs with your data:**
   ```bash
   kubectl get pv | grep Released
   ```

2. **For EACH Released PV, remove the claimRef:**
   ```bash
   kubectl patch pv kafka-data-0 -p '{"spec":{"claimRef":null}}'
   kubectl patch pv kafka-data-1 -p '{"spec":{"claimRef":null}}'
   kubectl patch pv kafka-data-2 -p '{"spec":{"claimRef":null}}'
   ```

   This changes status from "Released" to "Available"

3. **BEFORE recreating Kafka CR, create PVCs manually with volumeName:**
   ```yaml
   apiVersion: v1
   kind: PersistentVolumeClaim
   metadata:
     name: data0-kafka-0
     namespace: confluent
   spec:
     storageClassName: kafka-local-storage
     accessModes:
       - ReadWriteOnce
     resources:
       requests:
         storage: 10Gi
     volumeName: kafka-data-0  # CRITICAL: Force binding to specific PV
   ---
   apiVersion: v1
   kind: PersistentVolumeClaim
   metadata:
     name: data0-kafka-1
     namespace: confluent
   spec:
     storageClassName: kafka-local-storage
     accessModes:
       - ReadWriteOnce
     resources:
       requests:
         storage: 10Gi
     volumeName: kafka-data-1
   ---
   apiVersion: v1
   kind: PersistentVolumeClaim
   metadata:
     name: data0-kafka-2
     namespace: confluent
   spec:
     storageClassName: kafka-local-storage
     accessModes:
       - ReadWriteOnce
     resources:
       requests:
         storage: 10Gi
     volumeName: kafka-data-2
   ```

4. **Apply PVCs (use the manifests/static-pvcs.yaml file):**
   ```bash
   kubectl apply -f manifests/static-pvcs.yaml
   ```

5. **Verify correct PV-to-PVC bindings:**
   ```bash
   kubectl get pvc -n confluent -o custom-columns=NAME:.metadata.name,VOLUME:.spec.volumeName | grep kafka
   ```

   **Expected output:**
   ```
   data0-kafka-0    kafka-data-0
   data0-kafka-1    kafka-data-1
   data0-kafka-2    kafka-data-2
   ```

6. **NOW recreate Kafka CR:**
   ```bash
   kubectl apply -f manifests/confluent-platform.yaml
   ```

7. **Wait for Kafka pods to be ready:**
   ```bash
   kubectl wait --for=condition=ready pod -l app=kafka -n confluent --timeout=180s
   ```

8. **Verify data persists:**
   ```bash
   kcat -F config/kcat-ksqldb.config -C -t test-topic -o beginning -e
   ```

The StatefulSet will use your manually created PVCs which are bound to the old PVs with data.

**IMPORTANT**: The `volumeName` field in the PVC spec is CRITICAL. Without it, Kubernetes will bind PVCs randomly to available PVs, causing node ID mismatch errors.

### Option 5: Use Volume Snapshots (Production)

For production, use VolumeSnapshots before making changes:

1. **Create VolumeSnapshotClass:**
   ```yaml
   apiVersion: snapshot.storage.k8s.io/v1
   kind: VolumeSnapshotClass
   metadata:
     name: kafka-snapshot-class
   driver: <your-csi-driver>  # e.g., ebs.csi.aws.com
   deletionPolicy: Retain
   ```

2. **Snapshot all Kafka PVCs before deletion:**
   ```bash
   for i in 0 1 2; do
     cat <<EOF | kubectl apply -f -
   apiVersion: snapshot.storage.k8s.io/v1
   kind: VolumeSnapshot
   metadata:
     name: kafka-$i-snapshot-$(date +%Y%m%d-%H%M%S)
     namespace: confluent
   spec:
     volumeSnapshotClassName: kafka-snapshot-class
     source:
       persistentVolumeClaimName: data0-kafka-$i
   EOF
   done
   ```

3. **Restore from snapshot:**
   ```yaml
   apiVersion: v1
   kind: PersistentVolumeClaim
   metadata:
     name: data0-kafka-0
     namespace: confluent
   spec:
     accessModes:
       - ReadWriteOnce
     resources:
       requests:
         storage: 10G
     storageClassName: hostpath-retain
     dataSource:
       name: kafka-0-snapshot-20260208-123456
       kind: VolumeSnapshot
       apiGroup: snapshot.storage.k8s.io
   ```

## Current Situation - Cleanup

You have multiple Released PVs cluttering your cluster. Let's clean up:

```bash
# List all Released PVs (these contain old data)
kubectl get pv | grep Released

# IMPORTANT: Make sure you don't need any of this data!
# Then delete Released PVs:
kubectl get pv -o json | jq -r '.items[] | select(.status.phase=="Released") | .metadata.name' | xargs kubectl delete pv

# Or delete specific ones:
kubectl delete pv pvc-54a2573e-33fe-42cf-822f-cfe82d1f4e3a
```

## Best Practices Going Forward

### 1. Never Delete Kafka CR for Routine Operations

❌ **Don't do this:**
```bash
kubectl delete kafka kafka -n confluent  # Data will be lost!
kubectl apply -f manifests/confluent-platform.yaml
```

✅ **Do this instead:**
```bash
# For config changes
kubectl apply -f manifests/confluent-platform.yaml

# For rolling restart
# Update annotation: kafkacluster-manual-roll: "2" (increment)
kubectl apply -f manifests/confluent-platform.yaml
```

### 2. Use Kafka Topic CRDs

Topic metadata survives cluster deletion if using CRDs:

```yaml
apiVersion: platform.confluent.io/v1beta1
kind: KafkaTopic
metadata:
  name: my-topic
  namespace: confluent
spec:
  replicas: 3
  partitionCount: 6
```

Topics created via CRD are managed by CFK and their configuration is preserved.

### 3. Regular Backups

Even with Retain policy, implement backups:

**A. MirrorMaker 2 for continuous replication:**
```yaml
apiVersion: platform.confluent.io/v1beta1
kind: Connect
metadata:
  name: connect-mirror
spec:
  # Configure MM2 to replicate to backup cluster
```

**B. Topic data export:**
```bash
# Export specific topic
kcat -F config/kcat-ksqldb.config -C -t my-topic -o beginning > backup.json

# Restore
cat backup.json | kcat -F config/kcat-ksqldb.config -P -t my-topic
```

**C. Volume-level snapshots (cloud native):**
```bash
# AWS EBS Snapshot
aws ec2 create-snapshot --volume-id vol-xxx --description "Kafka data backup"

# Azure Disk Snapshot
az snapshot create --resource-group myRG --source myDisk --name mySnapshot

# GCP Persistent Disk Snapshot
gcloud compute disks snapshot myDisk --snapshot-names=mySnapshot
```

### 4. Test Your Recovery Procedure

**Create a test environment and practice:**

1. Create test cluster with data
2. Simulate failure (delete CR)
3. Attempt recovery using Option 4 above
4. Verify data integrity
5. Document timing and steps

### 5. Monitoring

Alert on:
- PV status changes (Bound → Released)
- PVC deletion events
- Topic data loss
- Replication factor violations

**Example Prometheus alert:**
```yaml
- alert: KafkaPVReleased
  expr: kube_persistentvolume_status_phase{persistentvolume=~".*kafka.*", phase="Released"} == 1
  labels:
    severity: critical
  annotations:
    summary: "Kafka PV {{ $labels.persistentvolume }} is Released - data at risk!"
```

## What Retain Policy Actually Protects

Retain policy protects against:
- ✅ Accidental `kubectl delete pvc` commands
- ✅ Namespace deletion
- ✅ StorageClass deletion
- ✅ Administrator mistakes

Retain policy does NOT protect against:
- ❌ Kafka CR deletion (new PVCs are created)
- ❌ Application bugs that corrupt data
- ❌ Disk failures
- ❌ Cluster-wide disasters

## Summary

**The truth about "Retain" policy:**
- PVs are retained ✅
- But data is NOT automatically recovered ❌
- You need manual intervention to rebind old PVs to new PVCs

**Real solutions:**
1. **Don't delete Kafka CR** - use apply/rollout instead
2. **Use volume snapshots** for backup
3. **Practice recovery procedures** regularly
4. **Implement continuous replication** to backup cluster

**Your current protection:**
- ✅ PVs won't be deleted
- ✅ You CAN manually recover data
- ❌ It's NOT automatic
- ❌ It requires manual PV rebinding

## Key Learnings from Testing (2026-02-08)

### What We Tested:
1. ✅ Static provisioning with Retain policy following official Confluent docs
2. ✅ Deleting Kafka CR and observing PV behavior
3. ✅ Manual PV recovery by clearing claimRefs
4. ✅ Pre-creating PVCs with volumeName field
5. ✅ Verifying data persistence after recovery

### Critical Discoveries:

**Discovery #1: Random PV Binding**
When Kafka CR is deleted and recreated WITHOUT pre-creating PVCs:
- PVCs are deleted with the CR
- PVs enter "Released" state
- Clearing claimRefs makes PVs "Available"
- New PVCs bind randomly to available PVs
- Result: Node ID mismatch errors (e.g., "Stored node id 2 doesn't match previous node id 1")

**Discovery #2: The volumeName Field is Critical**
Pre-creating PVCs with the `volumeName` field:
```yaml
spec:
  volumeName: kafka-data-0  # Forces binding to specific PV
```
- Ensures correct PV-to-PVC mappings
- Prevents node ID mismatch errors
- Enables data persistence across CR deletions

**Discovery #3: Complete Recovery Procedure**
The working procedure (tested and verified):
1. Delete Kafka CR
2. Wait for PVCs to be deleted
3. Clear claimRefs from PVs: `kubectl patch pv <pv-name> -p '{"spec":{"claimRef":null}}'`
4. Pre-create PVCs with volumeName: `kubectl apply -f manifests/static-pvcs.yaml`
5. Verify bindings before proceeding
6. Recreate Kafka CR
7. Data persists successfully!

### Files Created/Updated:
- `manifests/static-storage-class.yaml` - StorageClass with kubernetes.io/no-provisioner
- `manifests/static-pvs.yaml` - Static PVs with local volumes and Retain policy
- `manifests/static-pvcs.yaml` - PVCs with volumeName field for correct bindings
- `manifests/confluent-platform.yaml` - Updated with storageClass.name references
- `docs/DATA-PERSISTENCE-SOLUTION.md` - This documentation

### Recommended Next Steps:
1. Create automation scripts for PV recovery/rebinding
2. Implement pre-deletion snapshot automation
3. Test recovery procedures in staging environment
4. Add monitoring for PV status changes
5. Document operational runbooks for data recovery
