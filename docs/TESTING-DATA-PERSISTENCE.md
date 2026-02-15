# Testing Data Persistence - Step-by-Step Guide

This guide walks you through testing the data persistence setup to verify that Kafka data survives CR deletion and can be recovered.

**Status**: ✅ Tested and verified working on 2026-02-08 with Confluent Platform 7.9.0

## Prerequisites

- Kafka cluster deployed with static provisioning (see README.md)
- kcat installed and configured
- kubectl access to the cluster

## Overview

This test will:
1. Create a test topic
2. Produce test messages
3. Verify messages are stored
4. Delete the Kafka CR
5. Verify PVs are retained
6. Recover the data using manual PV rebinding
7. Verify messages persist after recovery

**Expected Duration**: 15-20 minutes

## Test Procedure

### Step 1: Verify Cluster is Running

```bash
# Check all pods are running
kubectl get pods -n confluent

# Expected output: All pods should show 1/1 READY
# NAME                                  READY   STATUS    RESTARTS   AGE
# confluent-operator-xxxxx              1/1     Running   0          Xh
# connect-0                             1/1     Running   0          Xm
# controlcenter-0                       1/1     Running   0          Xm
# kafka-0                               1/1     Running   0          Xm
# kafka-1                               1/1     Running   0          Xm
# kafka-2                               1/1     Running   0          Xm
# kafkarestproxy-0                      1/1     Running   0          Xm
# kraftcontroller-0                     1/1     Running   0          Xm
# ksqldb-0                              1/1     Running   0          Xm
# schemaregistry-0                      1/1     Running   0          Xm
```

### Step 2: Check Current PV/PVC Bindings

```bash
# Check PVs
kubectl get pv | grep kafka-data

# Expected output:
# kafka-data-0         10Gi       RWO            Retain           Bound    confluent/data0-kafka-0
# kafka-data-1         10Gi       RWO            Retain           Bound    confluent/data0-kafka-1
# kafka-data-2         10Gi       RWO            Retain           Bound    confluent/data0-kafka-2

# Check PVCs with their volume bindings
kubectl get pvc -n confluent -o custom-columns=NAME:.metadata.name,STATUS:.status.phase,VOLUME:.spec.volumeName | grep kafka

# Expected output (CRITICAL - must match correctly):
# data0-kafka-0         Bound    kafka-data-0
# data0-kafka-1         Bound    kafka-data-1
# data0-kafka-2         Bound    kafka-data-2
```

**✅ Checkpoint**: PVCs should be bound to their corresponding PVs (kafka-0 → kafka-data-0, etc.)

### Step 3: Create Test Topic

```bash
# Create a test topic using Kafka Topic CRD
cat <<EOF | kubectl apply -f -
apiVersion: platform.confluent.io/v1beta1
kind: KafkaTopic
metadata:
  name: persistence-test
  namespace: confluent
spec:
  replicas: 3
  partitionCount: 6
  configs:
    retention.ms: "604800000"
    cleanup.policy: "delete"
EOF

# Wait for topic to be created
sleep 5

# Verify topic exists
kubectl get kafkatopic -n confluent persistence-test

# Expected output:
# NAME               REPLICAS   PARTITION   STATUS    AGE
# persistence-test   3          6           CREATED   Xs
```

**✅ Checkpoint**: Topic should show STATUS as CREATED

### Step 4: Produce Test Messages

```bash
# Produce 10 test messages with timestamps
for i in {1..10}; do
  echo "Test message $i - $(date '+%Y-%m-%d %H:%M:%S')" | \
    kcat -F config/kcat-ksqldb.config -P -t persistence-test
  echo "Produced message $i"
  sleep 0.5
done

# Expected output:
# Produced message 1
# Produced message 2
# ...
# Produced message 10
```

### Step 5: Verify Messages are Stored

```bash
# Consume all messages from the beginning
kcat -F config/kcat-ksqldb.config -C -t persistence-test -o beginning -e

# Expected output:
# Test message 1 - 2026-02-08 12:34:56
# Test message 2 - 2026-02-08 12:34:57
# ...
# Test message 10 - 2026-02-08 12:35:01
# % Reached end of topic persistence-test [X] at offset Y
```

**✅ Checkpoint**: You should see all 10 messages

### Step 6: Record Current State (For Verification)

```bash
# Save current PV information
kubectl get pv -o yaml | grep -A 20 "name: kafka-data-" > /tmp/pvs-before.txt

# Count total messages
MESSAGE_COUNT=$(kcat -F config/kcat-ksqldb.config -C -t persistence-test -o beginning -e 2>/dev/null | wc -l)
echo "Message count before deletion: $MESSAGE_COUNT"

# Expected output:
# Message count before deletion: 10
```

### Step 7: Delete Kafka CR (Simulating Disaster)

**⚠️ WARNING**: This will delete the Kafka Custom Resource. PVCs will be deleted but PVs should be retained.

```bash
# Delete the Kafka CR
kubectl delete kafka kafka -n confluent

# Wait for deletion to complete
kubectl wait --for=delete pod -l app=kafka -n confluent --timeout=120s

# Expected output:
# kafka.platform.confluent.io "kafka" deleted
# pod "kafka-0" deleted
# pod "kafka-1" deleted
# pod "kafka-2" deleted
```

### Step 8: Verify PVs are Retained in "Released" State

```bash
# Check PV status - should be "Released" not "Bound"
kubectl get pv | grep kafka-data

# Expected output:
# kafka-data-0         10Gi       RWO            Retain           Released   confluent/data0-kafka-0
# kafka-data-1         10Gi       RWO            Retain           Released   confluent/data0-kafka-1
# kafka-data-2         10Gi       RWO            Retain           Released   confluent/data0-kafka-2
```

**✅ Checkpoint**: PVs should be in "Released" state, NOT deleted

```bash
# Check that PVCs are deleted
kubectl get pvc -n confluent | grep kafka

# Expected output: (should be empty or not found)
# No resources found in confluent namespace.
```

**✅ Checkpoint**: PVCs should be deleted

```bash
# Verify data is still on the PVs by checking PV details
kubectl describe pv kafka-data-0 | grep -A 5 "Claim:"

# Expected output should show the old claim reference:
# Claim:           confluent/data0-kafka-0
```

### Step 9: Manual Data Recovery - Clear PV claimRefs

**This is the CRITICAL step for data recovery**

```bash
# Clear claimRefs from all Kafka PVs to make them "Available"
kubectl patch pv kafka-data-0 -p '{"spec":{"claimRef":null}}'
kubectl patch pv kafka-data-1 -p '{"spec":{"claimRef":null}}'
kubectl patch pv kafka-data-2 -p '{"spec":{"claimRef":null}}'

# Expected output:
# persistentvolume/kafka-data-0 patched
# persistentvolume/kafka-data-1 patched
# persistentvolume/kafka-data-2 patched

# Verify PVs are now "Available"
kubectl get pv | grep kafka-data

# Expected output:
# kafka-data-0         10Gi       RWO            Retain           Available
# kafka-data-1         10Gi       RWO            Retain           Available
# kafka-data-2         10Gi       RWO            Retain           Available
```

**✅ Checkpoint**: PVs should now be in "Available" state

### Step 10: Pre-create PVCs with Correct volumeName Bindings

**This ensures PVCs bind to the correct PVs (prevents node ID mismatch errors)**

```bash
# Apply the static PVCs manifest
kubectl apply -f manifests/static-pvcs.yaml

# Expected output:
# persistentvolumeclaim/data0-kafka-0 created
# persistentvolumeclaim/data0-kafka-1 created
# persistentvolumeclaim/data0-kafka-2 created
# persistentvolumeclaim/data0-kraftcontroller-0 unchanged

# Verify PVCs bound to correct PVs
kubectl get pvc -n confluent -o custom-columns=NAME:.metadata.name,STATUS:.status.phase,VOLUME:.spec.volumeName | grep kafka

# Expected output (MUST match correctly):
# data0-kafka-0         Bound    kafka-data-0
# data0-kafka-1         Bound    kafka-data-1
# data0-kafka-2         Bound    kafka-data-2
```

**✅ CRITICAL Checkpoint**: PVCs MUST be bound to their corresponding PVs:
- data0-kafka-0 → kafka-data-0
- data0-kafka-1 → kafka-data-1
- data0-kafka-2 → kafka-data-2

If bindings are wrong, you'll get node ID mismatch errors!

### Step 11: Recreate Kafka CR

```bash
# Deploy Kafka CR (will use the existing PVCs we just created)
kubectl apply -f manifests/confluent-platform.yaml

# Expected output:
# kraftcontroller.platform.confluent.io/kraftcontroller unchanged
# kafka.platform.confluent.io/kafka created
# connect.platform.confluent.io/connect unchanged
# ...

# Wait for Kafka pods to be ready
kubectl wait --for=condition=ready pod -l app=kafka -n confluent --timeout=180s

# Expected output:
# pod/kafka-0 condition met
# pod/kafka-1 condition met
# pod/kafka-2 condition met
```

### Step 12: Verify Data Persisted

```bash
# Check topic still exists
kubectl get kafkatopic -n confluent persistence-test

# Expected output:
# NAME               REPLICAS   PARTITION   STATUS    AGE
# persistence-test   3          6           CREATED   Xm

# Consume all messages - should see the same messages from Step 5
kcat -F config/kcat-ksqldb.config -C -t persistence-test -o beginning -e

# Expected output:
# Test message 1 - 2026-02-08 12:34:56
# Test message 2 - 2026-02-08 12:34:57
# ...
# Test message 10 - 2026-02-08 12:35:01

# Count messages
MESSAGE_COUNT_AFTER=$(kcat -F config/kcat-ksqldb.config -C -t persistence-test -o beginning -e 2>/dev/null | wc -l)
echo "Message count after recovery: $MESSAGE_COUNT_AFTER"

# Expected output:
# Message count after recovery: 10
```

**✅ SUCCESS Checkpoint**: All 10 messages should be recovered!

### Step 13: Additional Verification - Produce New Messages

```bash
# Produce additional messages to verify cluster is fully functional
echo "New message after recovery - $(date '+%Y-%m-%d %H:%M:%S')" | \
  kcat -F config/kcat-ksqldb.config -P -t persistence-test

# Consume all messages including the new one
kcat -F config/kcat-ksqldb.config -C -t persistence-test -o beginning -e | tail -3

# Expected output:
# Test message 9 - 2026-02-08 12:35:00
# Test message 10 - 2026-02-08 12:35:01
# New message after recovery - 2026-02-08 12:45:30
```

**✅ FINAL Checkpoint**: Cluster should be fully functional with all data intact

## Test Results Summary

After completing this test, you should have verified:

- ✅ **Data is written to PVs**: Messages stored in Kafka
- ✅ **PVs survive CR deletion**: PVs enter "Released" state (not deleted)
- ✅ **Data is preserved on PVs**: Old data remains on the volumes
- ✅ **Manual recovery works**: Clearing claimRefs makes PVs available
- ✅ **Correct PV bindings**: Pre-creating PVCs with volumeName ensures correct mappings
- ✅ **Data persists after recovery**: All original messages are accessible
- ✅ **Cluster is functional**: New messages can be produced/consumed

## Troubleshooting Test Failures

### Problem: Messages not found after recovery

**Possible causes:**
1. PVCs bound to wrong PVs (node ID mismatch)
2. PVs were actually deleted (check Retain policy)
3. Topic was deleted (check `kubectl get kafkatopic`)

**Solution:**
```bash
# Check PVC to PV mappings
kubectl get pvc -n confluent -o custom-columns=NAME:.metadata.name,VOLUME:.spec.volumeName

# If bindings are wrong, delete Kafka CR and repeat Steps 9-11
```

### Problem: Kafka pods won't start (node ID mismatch error)

**Error message:**
```
Stored node id 2 doesn't match previous node id 1 in /mnt/data/data0/logs/meta.properties
```

**Cause**: PVCs bound to wrong PVs

**Solution:**
```bash
# Delete Kafka CR
kubectl delete kafka kafka -n confluent

# Wait for PVCs to be deleted
kubectl wait --for=delete pvc/data0-kafka-0 -n confluent --timeout=60s

# Clear claimRefs again
kubectl patch pv kafka-data-0 -p '{"spec":{"claimRef":null}}'
kubectl patch pv kafka-data-1 -p '{"spec":{"claimRef":null}}'
kubectl patch pv kafka-data-2 -p '{"spec":{"claimRef":null}}'

# Pre-create PVCs with correct volumeName
kubectl apply -f manifests/static-pvcs.yaml

# VERIFY bindings are correct before proceeding
kubectl get pvc -n confluent -o custom-columns=NAME:.metadata.name,VOLUME:.spec.volumeName

# Recreate Kafka CR
kubectl apply -f manifests/confluent-platform.yaml
```

### Problem: PVs were deleted

**Cause**: Retain policy not set or PVs manually deleted

**Solution:**
- Data is lost
- Recreate PVs from scratch: `kubectl apply -f manifests/static-pvs.yaml`
- Deploy cluster fresh: `kubectl apply -f manifests/confluent-platform.yaml`

### Problem: PVCs stuck in "Pending"

**Cause**: `volumeBindingMode: WaitForFirstConsumer` delays binding until pod is scheduled

**Solution:**
- This is normal behavior
- PVCs will bind when Kafka pods are created
- Wait for Kafka CR to be applied and pods to be scheduled

## Cleanup After Test

```bash
# Delete test topic
kubectl delete kafkatopic persistence-test -n confluent

# Verify topic is deleted
kubectl get kafkatopic -n confluent
```

## Automation Script

Create a script to automate this test:

```bash
#!/bin/bash
# File: scripts/test-persistence.sh

set -e

echo "=== Kafka Data Persistence Test ==="
echo ""

# Step 1: Create topic and produce messages
echo "Step 1: Creating test topic and producing messages..."
cat <<EOF | kubectl apply -f -
apiVersion: platform.confluent.io/v1beta1
kind: KafkaTopic
metadata:
  name: persistence-test
  namespace: confluent
spec:
  replicas: 3
  partitionCount: 6
EOF

sleep 5

for i in {1..10}; do
  echo "Test message $i - $(date '+%Y-%m-%d %H:%M:%S')" | \
    kcat -F config/kcat-ksqldb.config -P -t persistence-test
done

echo "✅ Produced 10 messages"
echo ""

# Step 2: Verify messages
echo "Step 2: Verifying messages..."
MESSAGE_COUNT=$(kcat -F config/kcat-ksqldb.config -C -t persistence-test -o beginning -e 2>/dev/null | wc -l | tr -d ' ')
echo "✅ Found $MESSAGE_COUNT messages"
echo ""

# Step 3: Delete Kafka CR
echo "Step 3: Deleting Kafka CR..."
kubectl delete kafka kafka -n confluent
kubectl wait --for=delete pod -l app=kafka -n confluent --timeout=120s
echo "✅ Kafka CR deleted"
echo ""

# Step 4: Verify PVs retained
echo "Step 4: Verifying PVs retained..."
PV_COUNT=$(kubectl get pv | grep -c "kafka-data-" || true)
if [ "$PV_COUNT" -eq 3 ]; then
  echo "✅ All 3 PVs retained"
else
  echo "❌ ERROR: Expected 3 PVs, found $PV_COUNT"
  exit 1
fi
echo ""

# Step 5: Recovery
echo "Step 5: Performing recovery..."
kubectl patch pv kafka-data-0 -p '{"spec":{"claimRef":null}}'
kubectl patch pv kafka-data-1 -p '{"spec":{"claimRef":null}}'
kubectl patch pv kafka-data-2 -p '{"spec":{"claimRef":null}}'
kubectl apply -f manifests/static-pvcs.yaml
echo "✅ PVCs recreated with correct bindings"
echo ""

# Step 6: Recreate Kafka CR
echo "Step 6: Recreating Kafka CR..."
kubectl apply -f manifests/confluent-platform.yaml
kubectl wait --for=condition=ready pod -l app=kafka -n confluent --timeout=180s
echo "✅ Kafka cluster running"
echo ""

# Step 7: Verify data persisted
echo "Step 7: Verifying data persisted..."
sleep 10  # Wait for cluster to stabilize
MESSAGE_COUNT_AFTER=$(kcat -F config/kcat-ksqldb.config -C -t persistence-test -o beginning -e 2>/dev/null | wc -l | tr -d ' ')
echo "Messages after recovery: $MESSAGE_COUNT_AFTER"

if [ "$MESSAGE_COUNT_AFTER" -eq 10 ]; then
  echo "✅ SUCCESS: All data persisted!"
else
  echo "❌ FAILURE: Expected 10 messages, found $MESSAGE_COUNT_AFTER"
  exit 1
fi

echo ""
echo "=== Test Completed Successfully ==="
```

**Usage:**
```bash
chmod +x scripts/test-persistence.sh
./scripts/test-persistence.sh
```

## Key Takeaways

1. **Static provisioning requires manual intervention** for data recovery
2. **The `volumeName` field in PVCs is critical** to prevent random PV bindings
3. **Always verify PVC-to-PV mappings** before recreating Kafka CR
4. **Data DOES persist** when following the correct recovery procedure
5. **Best practice**: Don't delete Kafka CR for routine operations

## Related Documentation

- [DATA-PERSISTENCE-SOLUTION.md](DATA-PERSISTENCE-SOLUTION.md) - Complete data persistence guide
- [README.md](../README.md) - Main project documentation
- [Official Confluent Docs](https://docs.confluent.io/operator/current/co-storage.html) - Static provisioning guide
