#!/bin/bash
#
# Setup PV Directories for Confluent Platform
#
# This script creates the required persistent volume directories
# on the Docker Desktop Kubernetes node.
#
# IMPORTANT: This is only needed for Docker Desktop / local development.
# In production, use proper storage provisioners (EBS, Azure Disk, etc.)
#
# Run this script:
# - After Docker Desktop restarts
# - Before deploying Confluent Platform for the first time
# - When you see "MountVolume.NewMounter initialization failed" errors

set -e

echo "=========================================="
echo "Setting up Persistent Volume Directories"
echo "=========================================="
echo ""

# Check if Docker Desktop Kubernetes is running
if ! kubectl cluster-info &> /dev/null; then
    echo "ERROR: Kubernetes cluster is not accessible"
    echo "Please ensure Docker Desktop Kubernetes is running"
    exit 1
fi

echo "✓ Kubernetes cluster is accessible"
echo ""

# Define required directories
DIRECTORIES=(
    "/tmp/kafka-data-0"
    "/tmp/kafka-data-1"
    "/tmp/kafka-data-2"
    "/tmp/kraftcontroller-data-0"
    "/tmp/controlcenter-data-0"
    "/tmp/ksqldb-data-0"
)

echo "Creating directories on Docker Desktop node..."
echo ""

# Create directories on Docker Desktop node
# This uses nsenter to access the Docker Desktop VM filesystem
docker run --rm --privileged --pid=host alpine:latest \
    nsenter -t 1 -m -u -n -i -- sh -c \
    "mkdir -p ${DIRECTORIES[@]} && \
     chmod -R 777 ${DIRECTORIES[@]} && \
     echo 'Directories created successfully'"

echo ""
echo "Verifying directory creation..."
echo ""

# Verify directories exist
docker run --rm --privileged --pid=host alpine:latest \
    nsenter -t 1 -m -u -n -i -- \
    ls -la /tmp/ | grep -E "(kafka|kraft|control|ksqldb)" || true

echo ""
echo "=========================================="
echo "✓ Setup Complete!"
echo "=========================================="
echo ""
echo "The following directories are now available:"
for dir in "${DIRECTORIES[@]}"; do
    echo "  - $dir"
done
echo ""
echo "You can now deploy Confluent Platform:"
echo "  kubectl apply -f manifests/confluent-platform.yaml"
echo ""
echo "NOTE: If you restart Docker Desktop, you'll need to"
echo "      run this script again to recreate directories."
echo ""