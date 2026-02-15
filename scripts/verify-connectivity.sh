#!/bin/bash

# Script to verify connectivity to Confluent Platform services through Ingress
# Run after updating /etc/hosts: bash verify-connectivity.sh

echo "========================================="
echo "Confluent Platform Connectivity Test"
echo "========================================="
echo ""

# Colors for output
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Test DNS resolution
test_dns() {
    local host=$1
    echo -n "Testing DNS for $host... "
    if ping -c 1 -W 1 "$host" &> /dev/null; then
        echo -e "${GREEN}✓${NC}"
        return 0
    else
        echo -e "${RED}✗${NC}"
        return 1
    fi
}

# Test HTTPS connectivity
test_https() {
    local host=$1
    local port=${2:-443}
    echo -n "Testing HTTPS connection to $host:$port... "

    # Use curl with timeout and ignore cert verification for testing
    if timeout 5 curl -k -s -o /dev/null -w "%{http_code}" "https://$host:$port" > /dev/null 2>&1; then
        echo -e "${GREEN}✓${NC}"
        return 0
    else
        echo -e "${RED}✗${NC}"
        return 1
    fi
}

# Test SSL/TLS handshake
test_ssl_handshake() {
    local host=$1
    local port=${2:-443}
    echo -n "Testing SSL handshake with $host:$port... "

    if timeout 5 openssl s_client -connect "$host:$port" -servername "$host" </dev/null 2>/dev/null | grep -q "Verify return code"; then
        echo -e "${GREEN}✓${NC}"
        return 0
    else
        echo -e "${RED}✗${NC}"
        return 1
    fi
}

echo "========================================="
echo "1. DNS Resolution Tests"
echo "========================================="
test_dns "kafka.psyncopate.ca"
test_dns "b0.psyncopate.ca"
test_dns "b1.psyncopate.ca"
test_dns "b2.psyncopate.ca"
test_dns "controlcenter.psyncopate.ca"
test_dns "ksqldb.psyncopate.ca"
test_dns "connect.psyncopate.ca"
test_dns "schemaregistry.psyncopate.ca"
test_dns "kafkarestproxy.psyncopate.ca"
echo ""

echo "========================================="
echo "2. NGINX Ingress Controller Status"
echo "========================================="
echo "Checking if NGINX Ingress is running..."
kubectl get pods -n ingress-nginx -l app.kubernetes.io/component=controller 2>/dev/null
echo ""

echo "========================================="
echo "3. Ingress Configuration"
echo "========================================="
echo "Checking Ingress routes..."
kubectl get ingress -n confluent 2>/dev/null
echo ""

echo "========================================="
echo "4. SSL/TLS Handshake Tests"
echo "========================================="
echo -e "${YELLOW}Note: This tests if SSL passthrough is working${NC}"
test_ssl_handshake "b0.psyncopate.ca"
test_ssl_handshake "b1.psyncopate.ca"
test_ssl_handshake "b2.psyncopate.ca"
echo ""

echo "========================================="
echo "5. Kafka Broker Advertised Listeners"
echo "========================================="
echo "Checking what Kafka brokers are advertising..."
kubectl exec -n confluent kafka-0 -- cat /opt/confluentinc/etc/kafka/kafka.properties 2>/dev/null | grep "advertised.listeners"
echo ""

echo "========================================="
echo "6. Control Center Web UI Test"
echo "========================================="
echo "Testing Control Center web interface..."
echo "URL: https://controlcenter.psyncopate.ca:443"
HTTP_CODE=$(curl -k -s -o /dev/null -w "%{http_code}" https://controlcenter.psyncopate.ca:443 2>/dev/null)
if [ "$HTTP_CODE" -eq 200 ] || [ "$HTTP_CODE" -eq 302 ] || [ "$HTTP_CODE" -eq 401 ]; then
    echo -e "${GREEN}✓ Control Center is accessible (HTTP $HTTP_CODE)${NC}"
else
    echo -e "${RED}✗ Control Center returned HTTP $HTTP_CODE${NC}"
fi
echo ""

echo "========================================="
echo "Summary"
echo "========================================="
echo ""
echo "If all tests passed, you can connect to Kafka using:"
echo ""
echo "  Bootstrap Server: kafka.psyncopate.ca:443"
echo "  Security Protocol: SSL"
echo "  Port: 443"
echo ""
echo "Web UIs:"
echo "  Control Center: https://controlcenter.psyncopate.ca:443"
echo ""
echo "Individual Brokers:"
echo "  Broker 0: b0.psyncopate.ca:443"
echo "  Broker 1: b1.psyncopate.ca:443"
echo "  Broker 2: b2.psyncopate.ca:443"
echo ""
echo "========================================="
