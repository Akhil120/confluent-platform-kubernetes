# DNS Setup for Confluent Platform External Access

## Overview

The Ingress is configured with SNI (Server Name Indication) routing to multiple Confluent Platform components. All traffic goes through the NGINX Ingress Controller on port 443.

## Configured Hosts

The following hostnames are configured in the Ingress:

### Kafka Cluster
- **kafka.psyncopate.ca** - Bootstrap service (load-balanced across all brokers)
- **b0.psyncopate.ca** - Kafka Broker 0
- **b1.psyncopate.ca** - Kafka Broker 1
- **b2.psyncopate.ca** - Kafka Broker 2

### Other Services
- **controlcenter.psyncopate.ca** - Confluent Control Center (Web UI)
- **ksqldb.psyncopate.ca** - KsqlDB Server
- **connect.psyncopate.ca** - Kafka Connect
- **schemaregistry.psyncopate.ca** - Schema Registry
- **kafkarestproxy.psyncopate.ca** - Kafka REST Proxy

## Ingress Controller Information

```bash
kubectl get svc -n ingress-nginx ingress-nginx-controller
```

**Current Setup (Docker Desktop):**
```
NAME                       TYPE           EXTERNAL-IP   PORT(S)
ingress-nginx-controller   LoadBalancer   localhost     80:xxxxx/TCP,443:xxxxx/TCP
```

All hostnames should resolve to: **localhost** (127.0.0.1)

## Option 1: /etc/hosts Configuration (Local Testing)

For Docker Desktop and local testing, add these entries to your `/etc/hosts` file:

### macOS/Linux

```bash
sudo nano /etc/hosts
```

Add these lines:
```
# Confluent Platform - Kafka
127.0.0.1 kafka.psyncopate.ca
127.0.0.1 b0.psyncopate.ca
127.0.0.1 b1.psyncopate.ca
127.0.0.1 b2.psyncopate.ca

# Confluent Platform - Other Services
127.0.0.1 controlcenter.psyncopate.ca
127.0.0.1 ksqldb.psyncopate.ca
127.0.0.1 connect.psyncopate.ca
127.0.0.1 schemaregistry.psyncopate.ca
127.0.0.1 kafkarestproxy.psyncopate.ca
```

### Windows

Edit `C:\Windows\System32\drivers\etc\hosts` (Run Notepad as Administrator)

Add the same entries as above.

### One-Line Command (macOS/Linux)

```bash
sudo tee -a /etc/hosts <<EOF

# Confluent Platform - Kafka
127.0.0.1 kafka.psyncopate.ca
127.0.0.1 b0.psyncopate.ca
127.0.0.1 b1.psyncopate.ca
127.0.0.1 b2.psyncopate.ca

# Confluent Platform - Other Services
127.0.0.1 controlcenter.psyncopate.ca
127.0.0.1 ksqldb.psyncopate.ca
127.0.0.1 connect.psyncopate.ca
127.0.0.1 schemaregistry.psyncopate.ca
127.0.0.1 kafkarestproxy.psyncopate.ca
EOF
```

## Option 2: DNS Server Configuration (Production)

For production bare metal deployments, configure your DNS server with A records.

First, get the external IP of the Ingress Controller:

```bash
kubectl get svc -n ingress-nginx ingress-nginx-controller -o jsonpath='{.status.loadBalancer.ingress[0].ip}'
```

### Example: BIND DNS Configuration

```
; Confluent Platform - Kafka
kafka.psyncopate.ca.          IN  A  <INGRESS_EXTERNAL_IP>
b0.psyncopate.ca.             IN  A  <INGRESS_EXTERNAL_IP>
b1.psyncopate.ca.             IN  A  <INGRESS_EXTERNAL_IP>
b2.psyncopate.ca.             IN  A  <INGRESS_EXTERNAL_IP>

; Confluent Platform - Other Services
controlcenter.psyncopate.ca.  IN  A  <INGRESS_EXTERNAL_IP>
ksqldb.psyncopate.ca.         IN  A  <INGRESS_EXTERNAL_IP>
connect.psyncopate.ca.        IN  A  <INGRESS_EXTERNAL_IP>
schemaregistry.psyncopate.ca. IN  A  <INGRESS_EXTERNAL_IP>
kafkarestproxy.psyncopate.ca. IN  A  <INGRESS_EXTERNAL_IP>
```

### Example: Cloud DNS (AWS Route53, GCP Cloud DNS, Azure DNS)

Create A records for each hostname pointing to `<INGRESS_EXTERNAL_IP>`.

## Option 3: Wildcard DNS (Simplest for Production)

Instead of individual A records, use a wildcard:

```
*.psyncopate.ca.  IN  A  <INGRESS_EXTERNAL_IP>
```

**Advantages:**
- Single DNS entry covers all services
- Easy to add new services
- No DNS changes needed for scaling

**Disadvantages:**
- Less granular control
- All subdomains resolve to the same IP

## Verification

### Test DNS Resolution

```bash
# Test each hostname
nslookup kafka.psyncopate.ca
nslookup b0.psyncopate.ca
nslookup controlcenter.psyncopate.ca
```

Expected output (with /etc/hosts):
```
Server:		127.0.0.1
Address:	127.0.0.1#53

Name:	kafka.psyncopate.ca
Address: 127.0.0.1
```

### Test SSL Connection

After DNS is configured, test SSL connectivity:

```bash
# Test Kafka broker connection (should show certificate info)
openssl s_client -connect b0.psyncopate.ca:443 -servername b0.psyncopate.ca

# Test Control Center (Web UI)
curl -k https://controlcenter.psyncopate.ca:443
```

### Test with Kafka Client

Create a `client.properties` file:

```properties
bootstrap.servers=kafka.psyncopate.ca:443
security.protocol=SSL
ssl.truststore.location=/path/to/truststore.jks
ssl.truststore.password=mystorepassword
ssl.keystore.location=/path/to/keystore.jks
ssl.keystore.password=mystorepassword
ssl.key.password=mypassword
```

Test connection:
```bash
kafka-topics --bootstrap-server kafka.psyncopate.ca:443 \
  --command-config client.properties \
  --list
```

## Access URLs

Once DNS is configured, you can access:

### Kafka Clients
- **Bootstrap Server**: `kafka.psyncopate.ca:443`
- **Individual Brokers**:
  - `b0.psyncopate.ca:443`
  - `b1.psyncopate.ca:443`
  - `b2.psyncopate.ca:443`

### Web UIs
- **Control Center**: https://controlcenter.psyncopate.ca:443
- **Kafka REST Proxy**: https://kafkarestproxy.psyncopate.ca:443

### APIs
- **Schema Registry**: https://schemaregistry.psyncopate.ca:443
- **KsqlDB**: https://ksqldb.psyncopate.ca:443
- **Kafka Connect**: https://connect.psyncopate.ca:443

## Troubleshooting

### Issue: Name Resolution Fails

```bash
# Check /etc/hosts file (macOS/Linux)
cat /etc/hosts | grep psyncopate

# Check DNS query
dig kafka.psyncopate.ca

# Flush DNS cache (macOS)
sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder

# Flush DNS cache (Windows)
ipconfig /flushdns

# Flush DNS cache (Linux)
sudo systemd-resolve --flush-caches
```

### Issue: Connection Refused

```bash
# Verify Ingress is running
kubectl get pods -n ingress-nginx

# Check Ingress service has external IP
kubectl get svc -n ingress-nginx ingress-nginx-controller

# Verify Ingress routes are configured
kubectl describe ingress confluent-ingress -n confluent
```

### Issue: SSL Handshake Fails

```bash
# Check if SSL passthrough is enabled
kubectl get deployment ingress-nginx-controller -n ingress-nginx -o yaml | grep ssl-passthrough

# Check Kafka certificates are valid
kubectl exec -n confluent kafka-0 -- \
  openssl x509 -in /mnt/sslcerts/fullchain.pem -noout -text | grep -A 2 "Subject Alternative Name"

# Verify certificate includes the broker hostname
# Should show: DNS:b0.psyncopate.ca, DNS:b1.psyncopate.ca, etc.
```

### Issue: Wrong Certificate Error

Ensure your Kafka certificates include all the hostnames in their Subject Alternative Names (SANs).

Check certificate SANs:
```bash
cd /Users/akhilkondapaneni/Desktop/Fiserv/kafka-practice/certs/kafka
openssl x509 -in fullchain.pem -noout -text | grep -A 10 "Subject Alternative Name"
```

Should include:
- `DNS:kafka, DNS:*.kafka.confluent.svc.cluster.local`
- Individual pod names for internal communication

## Production Checklist

- [ ] DNS records created for all hostnames
- [ ] DNS propagation verified (can take up to 48 hours)
- [ ] SSL certificates include all external hostnames in SANs
- [ ] Firewall rules allow traffic to port 443
- [ ] NGINX Ingress Controller has external IP assigned
- [ ] mTLS client certificates distributed to clients
- [ ] Client applications configured with correct bootstrap server
- [ ] Monitoring configured for Ingress Controller
- [ ] Backup DNS servers configured (redundancy)

## Client Configuration Examples

### Java Producer/Consumer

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
from confluent_kafka import Producer

conf = {
    'bootstrap.servers': 'kafka.psyncopate.ca:443',
    'security.protocol': 'SSL',
    'ssl.ca.location': '/path/to/ca-cert.pem',
    'ssl.certificate.location': '/path/to/client-cert.pem',
    'ssl.key.location': '/path/to/client-key.pem'
}

producer = Producer(conf)
```

### Kafka CLI Tools

```bash
# List topics
kafka-topics --bootstrap-server kafka.psyncopate.ca:443 \
  --command-config client.properties \
  --list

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

## Summary

**Current Status:**
- ✅ Ingress configured with 9 hostnames
- ✅ SSL passthrough enabled
- ✅ SNI routing configured
- ⏳ DNS configuration needed (next step)

**Quick Start (Local Testing):**
```bash
# Add to /etc/hosts
sudo tee -a /etc/hosts <<EOF
127.0.0.1 kafka.psyncopate.ca b0.psyncopate.ca b1.psyncopate.ca b2.psyncopate.ca
127.0.0.1 controlcenter.psyncopate.ca ksqldb.psyncopate.ca connect.psyncopate.ca
127.0.0.1 schemaregistry.psyncopate.ca kafkarestproxy.psyncopate.ca
EOF

# Verify
curl -k https://controlcenter.psyncopate.ca:443
```

## Files Reference

- **Ingress Configuration**: `/Users/akhilkondapaneni/Desktop/Fiserv/kafka-practice/confluent-ingress.yaml`
- **Setup Documentation**: `/Users/akhilkondapaneni/Desktop/Fiserv/kafka-practice/ingress-setup.md`
- **This Guide**: `/Users/akhilkondapaneni/Desktop/Fiserv/kafka-practice/dns-setup.md`
