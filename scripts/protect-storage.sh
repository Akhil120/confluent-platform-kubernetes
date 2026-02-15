#!/bin/bash

# Script to protect storage volumes from deletion
# This patches all Kafka and KRaft PVs to use Retain reclaim policy

set -e

echo "=== Protecting Kafka Storage Volumes ==="
echo ""

# Get all PVs related to Kafka and KRaft
echo "Finding Kafka and KRaft persistent volumes..."
pvs=$(kubectl get pv -o json | jq -r '.items[] | select(.spec.claimRef.name | test("kafka|kraft")) | .metadata.name' 2>/dev/null)

if [ -z "$pvs" ]; then
    echo "No Kafka or KRaft PVs found."
    exit 0
fi

echo "Found the following PVs:"
echo "$pvs"
echo ""

# Patch each PV to Retain policy
for pv in $pvs; do
    current_policy=$(kubectl get pv $pv -o jsonpath='{.spec.persistentVolumeReclaimPolicy}')
    echo "PV: $pv - Current policy: $current_policy"

    if [ "$current_policy" == "Delete" ]; then
        echo "  Patching to Retain policy..."
        kubectl patch pv $pv -p '{"spec":{"persistentVolumeReclaimPolicy":"Retain"}}'
        echo "  ✅ Patched successfully"
    else
        echo "  ✅ Already set to Retain"
    fi
    echo ""
done

echo "=== Summary ==="
kubectl get pv -o custom-columns=NAME:.metadata.name,RECLAIM:.spec.persistentVolumeReclaimPolicy,CLAIM:.spec.claimRef.name | grep -E "NAME|kafka|kraft" || echo "No matching PVs found"

echo ""
echo "✅ Storage protection complete!"
echo ""
echo "Your Kafka data will now persist even if you delete the Kafka CR."
echo "To manually cleanup retained volumes later, use:"
echo "  kubectl delete pv <pv-name>"
