#!/bin/bash

# Script to add Confluent Platform entries to /etc/hosts
# Run with: sudo bash update-hosts.sh

echo "Adding Confluent Platform entries to /etc/hosts..."

# Check if running with sudo
if [ "$EUID" -ne 0 ]; then
    echo "Please run with sudo: sudo bash update-hosts.sh"
    exit 1
fi

# Backup /etc/hosts
cp /etc/hosts /etc/hosts.backup.$(date +%Y%m%d_%H%M%S)
echo "Backup created: /etc/hosts.backup.$(date +%Y%m%d_%H%M%S)"

# Add entries (if not already present)
add_entry() {
    local ip=$1
    local host=$2
    if ! grep -q "$host" /etc/hosts; then
        echo "$ip $host" | tee -a /etc/hosts
        echo "✓ Added: $host"
    else
        echo "○ Already exists: $host"
    fi
}

echo ""
echo "Adding Kafka broker entries..."
add_entry "127.0.0.1" "b0.psyncopate.ca"
add_entry "127.0.0.1" "b1.psyncopate.ca"
add_entry "127.0.0.1" "b2.psyncopate.ca"

echo ""
echo "Adding Confluent service entries..."
add_entry "127.0.0.1" "ksqldb.psyncopate.ca"
add_entry "127.0.0.1" "connect.psyncopate.ca"
add_entry "127.0.0.1" "schemaregistry.psyncopate.ca"
add_entry "127.0.0.1" "kafkarestproxy.psyncopate.ca"

echo ""
echo "✅ Done! /etc/hosts has been updated."
echo ""
echo "You can verify with: cat /etc/hosts | grep psyncopate"