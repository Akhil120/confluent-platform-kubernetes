# Confluent Platform Access Guide

## ✅ Setup Complete!

Your Confluent Platform is fully deployed and accessible through NGINX Ingress with static host-based routing.

## Architecture Overview

```
Client → DNS (localhost/127.0.0.1)
    ↓
    NGINX Ingress Controller (localhost:443)
    ↓ (SSL Passthrough with SNI routing)
    ↓
    Kafka Brokers / Confluent Services (mTLS)
```

## Verification Status

### DNS Resolution ✓
All 9 hostnames resolve correctly to `127.0.0.1`:
- ✅ kafka.psyncopate.ca
- ✅ b0.psyncopate.ca, b1.psyncopate.ca, b2.psyncopate.ca
- ✅ controlcenter.psyncopate.ca
- ✅ ksqldb.psyncopate.ca
- ✅ connect.psyncopate.ca
- ✅ schemaregistry.psyncopate.ca
- ✅ kafkarestproxy.psyncopate.ca

### Services Status ✓
- ✅ NGINX Ingress Controller running
- ✅ Ingress configured with all routes
- ✅ All 3 Kafka brokers running (b0, b1, b2)
- ✅ Control Center accessible (HTTP 200)
- ✅ All other services running

## Access Information

### 🌐 Web Interfaces

#### Confluent Control Center
- **URL**: https://controlcenter.psyncopate.ca:443
- **Status**: ✅ Accessible
- **Access**: Open in browser (self-signed cert warning is normal)

**Quick test:**
```bash
curl -k https://controlcenter.psyncopate.ca:443
```

### 📡 Kafka Cluster

#### Bootstrap Server
```
kafka.psyncopate.ca:443
```

#### Individual Brokers
- **Broker 0**: b0.psyncopate.ca:443
- **Broker 1**: b1.psyncopate.ca:443
- **Broker 2**: b2.psyncopate.ca:443

#### Advertised Listeners
```
EXTERNAL://b0.psyncopate.ca:443
INTERNAL://kafka-0.kafka.confluent.svc.cluster.local:9071
REPLICATION://kafka-0.kafka.confluent.svc.cluster.local:9072
```

### 🔌 API Endpoints

| Service | URL | Port |
|---------|-----|------|
| Schema Registry | https://schemaregistry.psyncopate.ca | 443 |
| Kafka REST Proxy | https://kafkarestproxy.psyncopate.ca | 443 |
| KsqlDB | https://ksqldb.psyncopate.ca | 443 |
| Kafka Connect | https://connect.psyncopate.ca | 443 |

## Client Configuration

### Java Clients

Create `client.properties`:
```properties
bootstrap.servers=kafka.psyncopate.ca:443
security.protocol=SSL
ssl.truststore.location=/path/to/ca-cert.jks
ssl.truststore.password=changeit
ssl.keystore.location=/path/to/client-cert.jks
ssl.keystore.password=changeit
ssl.key.password=changeit
```

### Python (confluent-kafka)

```python
from confluent_kafka import Producer, Consumer

conf = {
    'bootstrap.servers': 'kafka.psyncopate.ca:443',
    'security.protocol': 'SSL',
    'ssl.ca.location': '/path/to/ca-cert.pem',
    'ssl.certificate.location': '/path/to/client-cert.pem',
    'ssl.key.location': '/path/to/client-key.pem'
}

producer = Producer(conf)
consumer = Consumer({**conf, 'group.id': 'my-group'})
```

### Kafka CLI Tools

```bash
# List topics
kafka-topics --bootstrap-server kafka.psyncopate.ca:443 \
  --command-config client.properties \
  --list

# Create topic
kafka-topics --bootstrap-server kafka.psyncopate.ca:443 \
  --command-config client.properties \
  --create --topic test-topic \
  --partitions 3 --replication-factor 3

# Produce messages
kafka-console-producer --bootstrap-server kafka.psyncopate.ca:443 \
  --topic test-topic \
  --producer.config client.properties

# Consume messages
kafka-console-consumer --bootstrap-server kafka.psyncopate.ca:443 \
  --topic test-topic \
  --from-beginning \
  --consumer.config client.properties
```

## Certificate Requirements

### For Kafka Clients (mTLS)

You need:
1. **CA Certificate** - To trust the Kafka brokers
2. **Client Certificate** - For client authentication
3. **Client Private Key** - For encryption

**Locations:**
```bash
CA Cert:      /Users/akhilkondapaneni/Desktop/Fiserv/kafka-practice/certs/ca/ca-cert.pem
Kafka Certs:  /Users/akhilkondapaneni/Desktop/Fiserv/kafka-practice/certs/kafka/
```

### For Web Browsers (Control Center)

The browser will show a certificate warning (expected with self-signed certs):
1. Click "Advanced"
2. Click "Proceed to controlcenter.psyncopate.ca (unsafe)"

This is normal for development/testing environments.

## Testing Connectivity

### Quick Tests

```bash
# DNS resolution
ping -c 1 kafka.psyncopate.ca

# HTTPS connectivity (Control Center)
curl -k https://controlcenter.psyncopate.ca:443

# Check all services
bash /Users/akhilkondapaneni/Desktop/Fiserv/kafka-practice/verify-connectivity.sh
```

### Test Kafka with OpenSSL

```bash
# Test SSL connection to Kafka (requires client cert for full handshake)
openssl s_client -connect b0.psyncopate.ca:443 \
  -servername b0.psyncopate.ca \
  -cert /path/to/client-cert.pem \
  -key /path/to/client-key.pem \
  -CAfile /path/to/ca-cert.pem
```

## Troubleshooting

### Issue: "Name or service not known"

Check `/etc/hosts`:
```bash
cat /etc/hosts | grep psyncopate
```

Should show all 9 hostnames pointing to `127.0.0.1`.

### Issue: "Connection refused"

Check NGINX Ingress is running:
```bash
kubectl get pods -n ingress-nginx
kubectl get svc -n ingress-nginx ingress-nginx-controller
```

### Issue: Control Center not loading

1. Check pod status:
   ```bash
   kubectl get pods -n confluent controlcenter-0
   kubectl logs -n confluent controlcenter-0 --tail=50
   ```

2. Verify Ingress route:
   ```bash
   kubectl describe ingress confluent-ingress -n confluent | grep controlcenter
   ```

### Issue: SSL handshake fails (Kafka)

This is **expected** for basic connectivity tests. Kafka requires:
- Valid client certificate (for mTLS)
- Client certificate must be signed by the CA that Kafka trusts

The SSL handshake will succeed once you provide proper client certificates.

## Project Files

```
/Users/akhilkondapaneni/Desktop/Fiserv/kafka-practice/
├── confluent-platform.yaml      # Main CFK deployment
├── confluent-ingress.yaml       # Ingress configuration
├── ingress-setup.md             # Ingress documentation
├── dns-setup.md                 # DNS configuration guide
├── ACCESS-GUIDE.md              # This file
├── update-hosts.sh              # Script to update /etc/hosts
├── verify-connectivity.sh       # Connectivity verification
├── hosts-entries.txt            # /etc/hosts entries
├── generate-certs.sh            # Certificate generation script
└── certs/
    ├── ca/                      # CA certificates
    ├── kafka/                   # Kafka certificates
    ├── connect/                 # Connect certificates
    ├── controlcenter/           # Control Center certificates
    ├── ksqldb/                  # KsqlDB certificates
    ├── schema-registry/         # Schema Registry certificates
    ├── kafka-rest-proxy/        # REST Proxy certificates
    └── kraftcontroller/         # KRaft Controller certificates
```

## Next Steps

1. **✅ Access Control Center**
   ```
   Open: https://controlcenter.psyncopate.ca:443
   ```

2. **Create Test Topic** (via Control Center UI or CLI)

3. **Configure Kafka Clients**
   - Copy client certificates from `certs/` directory
   - Create `client.properties` with SSL configuration
   - Test with kafka-console-producer/consumer

4. **Production Deployment**
   - Replace `/etc/hosts` with proper DNS server configuration
   - Use real domain (not psyncopate.ca)
   - Deploy on bare metal VMs with external IPs
   - Configure monitoring and alerting

## Quick Reference Commands

```bash
# Check all pods
kubectl get pods -n confluent

# Check Ingress
kubectl get ingress -n confluent
kubectl describe ingress confluent-ingress -n confluent

# Check NGINX Ingress
kubectl get pods -n ingress-nginx
kubectl logs -n ingress-nginx deployment/ingress-nginx-controller --tail=50

# View Kafka broker config
kubectl exec -n confluent kafka-0 -- cat /opt/confluentinc/etc/kafka/kafka.properties | grep advertised

# Port forward (alternative access method)
kubectl port-forward -n confluent controlcenter-0 9021:9021
# Then access: http://localhost:9021

# Run connectivity tests
bash verify-connectivity.sh
```

## Summary

🎉 **Your Confluent Platform is ready!**

- ✅ 3 Kafka brokers running with mTLS
- ✅ All services exposed via NGINX Ingress
- ✅ DNS configured (via /etc/hosts)
- ✅ Control Center accessible at https://controlcenter.psyncopate.ca:443
- ✅ Bootstrap server: kafka.psyncopate.ca:443

**Start using it:**
1. Open Control Center in your browser
2. Create a test topic
3. Configure your Kafka clients with SSL certificates
4. Start producing/consuming messages!

---

**Need Help?**
- Check logs: `kubectl logs -n confluent <pod-name>`
- Run diagnostics: `bash verify-connectivity.sh`
- Review docs: `ingress-setup.md` and `dns-setup.md`
