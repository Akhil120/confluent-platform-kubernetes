# Confluent Platform on Kubernetes

A production-ready Confluent Platform deployment on Kubernetes using Confluent for Kubernetes (CFK) operator with mTLS security, NGINX Ingress, and external access via static host-based routing.

## Table of Contents

- [Architecture Overview](#architecture-overview)
- [Features](#features)
- [Prerequisites](#prerequisites)
- [Project Structure](#project-structure)
- [Quick Start](#quick-start)
- [Detailed Setup](#detailed-setup)
- [Usage Examples](#usage-examples)
- [Troubleshooting](#troubleshooting)
- [Documentation](#documentation)

## Architecture Overview

This deployment includes:

- **Kafka Cluster**: 3 broker nodes running in KRaft mode (no Zookeeper)
- **Schema Registry**: Centralized schema management
- **Kafka Connect**: Data integration framework
- **ksqlDB**: Stream processing engine
- **Control Center**: Web-based management UI
- **Kafka REST Proxy**: RESTful interface to Kafka

### Key Architectural Decisions

1. **Security**: mTLS enabled on all Kafka listeners (EXTERNAL, INTERNAL, REPLICATION)
2. **External Access**: Static host-based routing via NGINX Ingress with SSL passthrough
3. **Certificates**: Self-signed certificates with custom CA (ConfluentCA)
4. **DNS**: Local /etc/hosts configuration pointing to 127.0.0.1 for development
5. **Platform**: Deployed on Docker Desktop Kubernetes

## Features

- ✅ Full Confluent Platform 7.9.0 deployment
- ✅ **Static PV provisioning with tested data persistence** ⭐
- ✅ mTLS authentication and encryption
- ✅ External access via NGINX Ingress on port 443
- ✅ SNI-based routing for individual broker access
- ✅ Self-signed certificates with external DNS names
- ✅ Declarative topic management via Kubernetes CRDs
- ✅ Bootstrap service for proper client discovery
- ✅ Monitoring and metrics via Control Center
- ✅ Tested producer/consumer connectivity with kcat

## ⚠️ Data Persistence - CRITICAL INFORMATION

**This deployment uses static provisioning for data persistence, but manual intervention is required to recover data after Kafka CR deletion.**

See [docs/DATA-PERSISTENCE-SOLUTION.md](docs/DATA-PERSISTENCE-SOLUTION.md) for complete details.

**Quick Summary:**
- ✅ PVs use Retain policy and won't be deleted
- ✅ Data recovery is possible with manual PV rebinding
- ❌ Data is NOT automatically recovered after CR deletion
- ⚠️ **Best Practice**: Don't delete Kafka CR for routine operations

**If You Delete Kafka CR:**
1. PVCs are deleted
2. PVs enter "Released" state (data preserved)
3. New PVCs bind randomly to PVs → node ID mismatch errors
4. **Solution**: Clear claimRefs, pre-create PVCs with volumeName, recreate CR

**Tested Recovery Procedure:**
```bash
# 1. Clear PV claimRefs
kubectl patch pv kafka-data-0 -p '{"spec":{"claimRef":null}}'
kubectl patch pv kafka-data-1 -p '{"spec":{"claimRef":null}}'
kubectl patch pv kafka-data-2 -p '{"spec":{"claimRef":null}}'

# 2. Pre-create PVCs with correct bindings
kubectl apply -f manifests/static-pvcs.yaml

# 3. Verify bindings (must match kafka-0 → kafka-data-0, etc.)
kubectl get pvc -n confluent -o custom-columns=NAME:.metadata.name,VOLUME:.spec.volumeName

# 4. Recreate Kafka CR
kubectl apply -f manifests/confluent-platform.yaml

# 5. Verify data persists
kcat -F config/kcat-ksqldb.config -C -t test-topic -o beginning
```

Status: ✅ Tested and verified working on 2026-02-08

**Want to test this yourself?** See [docs/TESTING-DATA-PERSISTENCE.md](docs/TESTING-DATA-PERSISTENCE.md) for a complete step-by-step testing guide.

## Prerequisites

### Required Software

- **Docker Desktop** with Kubernetes enabled
- **kubectl** (v1.28+)
- **Helm** (v3.0+)
- **openssl** (for certificate operations)
- **kcat** (formerly kafkacat) for testing
- **curl** for connectivity testing

### Kubernetes Cluster

- Running Kubernetes cluster (Docker Desktop, kind, minikube, etc.)
- At least 8GB RAM allocated to Docker Desktop
- LoadBalancer support (MetalLB for bare metal, or single LoadBalancer for Docker Desktop)

## Project Structure

```
kafka-practice/
├── README.md                          # This file
├── certs/                             # SSL certificates
│   ├── ca/                           # Certificate Authority
│   ├── kafka/                        # Kafka broker certificates
│   ├── connect/                      # Kafka Connect certificates
│   ├── control-center/               # Control Center certificates
│   ├── ksqldb/                       # ksqlDB certificates
│   ├── kafka-rest-proxy/             # REST Proxy certificates
│   ├── schema-registry/              # Schema Registry certificates
│   └── kraftcontroller/              # KRaft controller certificates
├── manifests/                         # Kubernetes manifests
│   ├── confluent-platform.yaml       # Main CFK deployment
│   ├── static-storage-class.yaml     # StorageClass for static provisioning
│   ├── static-pvs.yaml               # Pre-created PersistentVolumes
│   ├── static-pvcs.yaml              # Pre-created PersistentVolumeClaims
│   ├── confluent-ingress.yaml        # NGINX Ingress configuration
│   ├── kafka-bootstrap-service.yaml  # Kafka bootstrap service
│   └── kafka-topic-test.yaml         # Example topic CRD
├── scripts/                           # Utility scripts
│   ├── generate-certs.sh             # Generate all certificates
│   ├── setup-pv-directories.sh       # Create PV directories (Docker Desktop)
│   ├── update-hosts.sh               # Update /etc/hosts file
│   └── verify-connectivity.sh        # Test cluster connectivity
├── config/                            # Configuration files
│   └── kcat-ksqldb.config            # kcat client configuration
└── docs/                              # Additional documentation
    ├── DATA-PERSISTENCE-SOLUTION.md  # ⭐ Data persistence guide with recovery procedure
    ├── TESTING-DATA-PERSISTENCE.md   # ⭐ Step-by-step persistence testing guide
    ├── STORAGE-PRODUCTION.md         # ⭐ Local vs production storage differences
    ├── ACCESS-GUIDE.md               # Complete access guide
    ├── TESTING-SUMMARY.md            # Testing results
    ├── ingress-setup.md              # NGINX Ingress setup
    ├── dns-setup.md                  # DNS configuration guide
    └── hosts-entries.txt             # /etc/hosts entries
```

## Quick Start

### 1. Install Confluent for Kubernetes Operator

```bash
# Add Confluent Helm repository
helm repo add confluentinc https://packages.confluent.io/helm
helm repo update

# Create namespace
kubectl create namespace confluent

# Install CFK operator
helm upgrade --install confluent-operator confluentinc/confluent-for-kubernetes \
  --namespace confluent
```

### 2. Generate Certificates

```bash
cd scripts
chmod +x generate-certs.sh
./generate-certs.sh
```

This creates all required certificates with proper DNS names including:
- Internal Kubernetes DNS (e.g., `kafka-0.kafka.confluent.svc.cluster.local`)
- External DNS (e.g., `b0.psyncopate.ca`, `kafka.psyncopate.ca`)

### 3. Create Kubernetes Secrets

```bash
# Create secrets from generated certificates
kubectl create secret generic tls-kafka \
  --from-file=fullchain.pem=certs/kafka/fullchain.pem \
  --from-file=cacerts.pem=certs/kafka/cacerts.pem \
  --from-file=privkey.pem=certs/kafka/privkey.pem \
  --namespace confluent

kubectl create secret generic tls-connect \
  --from-file=fullchain.pem=certs/connect/fullchain.pem \
  --from-file=cacerts.pem=certs/connect/cacerts.pem \
  --from-file=privkey.pem=certs/connect/privkey.pem \
  --namespace confluent

kubectl create secret generic tls-controlcenter \
  --from-file=fullchain.pem=certs/control-center/fullchain.pem \
  --from-file=cacerts.pem=certs/control-center/cacerts.pem \
  --from-file=privkey.pem=certs/control-center/privkey.pem \
  --namespace confluent

kubectl create secret generic tls-ksqldb \
  --from-file=fullchain.pem=certs/ksqldb/fullchain.pem \
  --from-file=cacerts.pem=certs/ksqldb/cacerts.pem \
  --from-file=privkey.pem=certs/ksqldb/privkey.pem \
  --namespace confluent

kubectl create secret generic tls-schemaregistry \
  --from-file=fullchain.pem=certs/schema-registry/fullchain.pem \
  --from-file=cacerts.pem=certs/schema-registry/cacerts.pem \
  --from-file=privkey.pem=certs/schema-registry/privkey.pem \
  --namespace confluent

kubectl create secret generic tls-kafkarestproxy \
  --from-file=fullchain.pem=certs/kafka-rest-proxy/fullchain.pem \
  --from-file=cacerts.pem=certs/kafka-rest-proxy/cacerts.pem \
  --from-file=privkey.pem=certs/kafka-rest-proxy/privkey.pem \
  --namespace confluent

kubectl create secret generic tls-kraftcontroller \
  --from-file=fullchain.pem=certs/kraftcontroller/fullchain.pem \
  --from-file=cacerts.pem=certs/kraftcontroller/cacerts.pem \
  --from-file=privkey.pem=certs/kraftcontroller/privkey.pem \
  --namespace confluent
```

### 4. Install NGINX Ingress Controller

```bash
helm upgrade --install ingress-nginx ingress-nginx \
  --repo https://kubernetes.github.io/ingress-nginx \
  --namespace ingress-nginx --create-namespace \
  --set controller.extraArgs.enable-ssl-passthrough=true
```

### 5. Setup Persistent Volume Directories (Docker Desktop Only)

```bash
# Run setup script to create required PV directories
cd scripts
chmod +x setup-pv-directories.sh
./setup-pv-directories.sh
```

**Note:** This step is only required for Docker Desktop. Production environments use proper storage provisioners that handle this automatically.

### 6. Deploy Confluent Platform

```bash
# Deploy Confluent Platform components
kubectl apply -f manifests/confluent-platform.yaml

# Wait for all pods to be ready (takes 5-10 minutes)
kubectl get pods -n confluent -w
```

### 7. Create Bootstrap Service and Ingress

```bash
# Create Kafka bootstrap service
kubectl apply -f manifests/kafka-bootstrap-service.yaml

# Create Ingress for all services
kubectl apply -f manifests/confluent-ingress.yaml
```

### 8. Configure DNS

```bash
# Update /etc/hosts (requires sudo)
cd scripts
chmod +x update-hosts.sh
./update-hosts.sh
```

Or manually add to `/etc/hosts`:
```
127.0.0.1 kafka.psyncopate.ca
127.0.0.1 b0.psyncopate.ca
127.0.0.1 b1.psyncopate.ca
127.0.0.1 b2.psyncopate.ca
127.0.0.1 controlcenter.psyncopate.ca
127.0.0.1 ksqldb.psyncopate.ca
127.0.0.1 connect.psyncopate.ca
127.0.0.1 schemaregistry.psyncopate.ca
127.0.0.1 kafkarestproxy.psyncopate.ca
```

### 9. Trust the CA Certificate (Optional - Removes Browser Warning)

**macOS:**
```bash
sudo security add-trusted-cert -d -r trustRoot \
  -k /Library/Keychains/System.keychain \
  certs/control-center/cacerts.pem
```

**Linux:**
```bash
sudo cp certs/control-center/cacerts.pem /usr/local/share/ca-certificates/confluent-ca.crt
sudo update-ca-certificates
```

Restart your browser completely (Cmd+Q or Ctrl+Q) after trusting the certificate.

### 10. Verify Installation

```bash
# Check all pods are running
kubectl get pods -n confluent

# Verify connectivity
cd scripts
chmod +x verify-connectivity.sh
./verify-connectivity.sh

# Access Control Center
open https://controlcenter.psyncopate.ca:443
```

## Detailed Setup

### Certificate Generation

The `generate-certs.sh` script creates:

1. **Root CA**: Self-signed Certificate Authority (ConfluentCA)
2. **Component Certificates**: Individual certificates for each Confluent component
3. **SAN Configuration**: Subject Alternative Names include:
   - Internal Kubernetes DNS names
   - External DNS names (psyncopate.ca domain)
   - localhost and 127.0.0.1

**Modifying DNS Names:**

Edit `scripts/generate-certs.sh` and update the `EXTERNAL_DOMAIN` variable:
```bash
EXTERNAL_DOMAIN="yourdomain.com"
```

Then regenerate certificates and update secrets.

### Ingress Configuration

The NGINX Ingress uses **SSL Passthrough** to allow direct SSL connection between clients and Kafka brokers:

```yaml
annotations:
  nginx.ingress.kubernetes.io/ssl-passthrough: "true"
  nginx.ingress.kubernetes.io/ssl-redirect: "false"
  ingress.kubernetes.io/ssl-passthrough: "true"
  nginx.ingress.kubernetes.io/backend-protocol: "HTTPS"
```

**Why SSL Passthrough?**
- Kafka protocol requires direct SSL handshake with brokers
- Enables SNI-based routing for individual broker access
- Required for mTLS authentication

### External Access Architecture

1. **Bootstrap Service**: `kafka.psyncopate.ca:443` → `kafka-bootstrap` service
   - Used for initial cluster discovery
   - Returns broker list with external DNS names

2. **Individual Brokers**: `b0/b1/b2.psyncopate.ca:443` → `kafka-{0,1,2}-internal` services
   - Direct broker access for production/consumption
   - Required for Kafka protocol to function properly

3. **Other Services**:
   - Control Center: `controlcenter.psyncopate.ca:443`
   - Schema Registry: `schemaregistry.psyncopate.ca:443`
   - ksqlDB: `ksqldb.psyncopate.ca:443`
   - Kafka Connect: `connect.psyncopate.ca:443`
   - REST Proxy: `kafkarestproxy.psyncopate.ca:443`

## Usage Examples

### Using kcat (Command Line Client)

**List Cluster Metadata:**
```bash
kcat -F config/kcat-ksqldb.config -L
```

**Produce Messages:**
```bash
echo "Hello Kafka" | kcat -F config/kcat-ksqldb.config -P -t my-topic
```

**Consume Messages:**
```bash
kcat -F config/kcat-ksqldb.config -C -t my-topic -o beginning
```

### Managing Topics with Kubernetes CRD

**Create Topic:**
```bash
cat <<EOF | kubectl apply -f -
apiVersion: platform.confluent.io/v1beta1
kind: KafkaTopic
metadata:
  name: my-topic
  namespace: confluent
spec:
  replicas: 3
  partitionCount: 6
  configs:
    cleanup.policy: "delete"
    retention.ms: "604800000"
EOF
```

**List Topics:**
```bash
kubectl get kafkatopic -n confluent
```

**Delete Topic:**
```bash
kubectl delete kafkatopic my-topic -n confluent
```

### Java Application Configuration

**Producer Configuration:**
```properties
bootstrap.servers=kafka.psyncopate.ca:443
security.protocol=SSL
ssl.truststore.location=/path/to/truststore.jks
ssl.truststore.password=changeit
ssl.keystore.location=/path/to/keystore.jks
ssl.keystore.password=changeit
ssl.key.password=changeit
```

**Converting PEM to JKS:**
```bash
# Create truststore
keytool -import -file certs/ksqldb/cacerts.pem \
  -alias confluent-ca -keystore truststore.jks

# Create keystore
openssl pkcs12 -export \
  -in certs/ksqldb/fullchain.pem \
  -inkey certs/ksqldb/privkey.pem \
  -out keystore.p12 -name ksqldb

keytool -importkeystore \
  -srckeystore keystore.p12 -srcstoretype PKCS12 \
  -destkeystore keystore.jks -deststoretype JKS
```

### Python Application Example

```python
from confluent_kafka import Producer, Consumer

config = {
    'bootstrap.servers': 'kafka.psyncopate.ca:443',
    'security.protocol': 'SSL',
    'ssl.ca.location': 'certs/ksqldb/cacerts.pem',
    'ssl.certificate.location': 'certs/ksqldb/fullchain.pem',
    'ssl.key.location': 'certs/ksqldb/privkey.pem',
}

# Producer
producer = Producer(config)
producer.produce('my-topic', value='Hello Kafka')
producer.flush()

# Consumer
consumer_config = {**config, 'group.id': 'my-group', 'auto.offset.reset': 'earliest'}
consumer = Consumer(consumer_config)
consumer.subscribe(['my-topic'])

msg = consumer.poll(1.0)
if msg:
    print(f'Received: {msg.value().decode("utf-8")}')
```

## Troubleshooting

### Common Issues

#### 1. Pods Not Starting

**Check pod status:**
```bash
kubectl get pods -n confluent
kubectl describe pod <pod-name> -n confluent
kubectl logs <pod-name> -n confluent
```

**Common causes:**
- Insufficient resources (increase Docker Desktop RAM)
- Certificate secrets missing
- Configuration errors in confluent-platform.yaml

#### 2. Cannot Connect to Kafka

**Verify DNS resolution:**
```bash
nslookup kafka.psyncopate.ca
# Should return 127.0.0.1
```

**Test SSL connection:**
```bash
openssl s_client -connect b0.psyncopate.ca:443 -servername b0.psyncopate.ca
# Should show "Verify return code: 0 (ok)"
```

**Check Ingress:**
```bash
kubectl get ingress -n confluent
kubectl describe ingress confluent-ingress -n confluent
```

#### 3. SSL Handshake Failures

**Verify certificates include external DNS:**
```bash
openssl x509 -in certs/kafka/fullchain.pem -noout -text | grep -A 10 "Subject Alternative Name"
# Should show b0.psyncopate.ca, b1.psyncopate.ca, b2.psyncopate.ca
```

**Regenerate certificates if needed:**
```bash
cd scripts
./generate-certs.sh
# Then recreate secrets and restart pods
```

#### 4. Browser Shows Security Warning

**Trust the CA certificate** (see step 8 in Quick Start)

**Or proceed anyway:**
- Click "Advanced" → "Proceed to controlcenter.psyncopate.ca"

#### 5. Persistent Volume Mount Failures

**Symptoms:**
```bash
kubectl get pods -n confluent
# Shows: kafka-0, kafka-1, kafka-2, kraftcontroller-0 in Error or CrashLoopBackOff

kubectl describe pod kafka-0 -n confluent
# Shows: "MountVolume.NewMounter initialization failed for volume 'kafka-data-0'"
# Shows: "path '/tmp/kafka-data-0' does not exist"
```

**Root Cause:**
On Docker Desktop, persistent volume directories don't survive restarts. The PV directories need to exist on the Docker Desktop node filesystem.

**Solution - Quick Fix:**
```bash
# Run the setup script to create all required directories
cd scripts
chmod +x setup-pv-directories.sh
./setup-pv-directories.sh

# Restart failed pods
kubectl delete pod kafka-0 kafka-1 kafka-2 kraftcontroller-0 -n confluent
```

**Solution - Manual Fix:**
```bash
# Create directories on Docker Desktop node
docker run --rm --privileged --pid=host alpine:latest \
  nsenter -t 1 -m -u -n -i -- sh -c \
  'mkdir -p /tmp/kafka-data-0 /tmp/kafka-data-1 /tmp/kafka-data-2 \
   /tmp/kraftcontroller-data-0 /tmp/controlcenter-data-0 /tmp/ksqldb-data-0 && \
   chmod -R 777 /tmp/kafka-data-0 /tmp/kafka-data-1 /tmp/kafka-data-2 \
   /tmp/kraftcontroller-data-0 /tmp/controlcenter-data-0 /tmp/ksqldb-data-0'

# Verify directories were created
docker run --rm --privileged --pid=host alpine:latest \
  nsenter -t 1 -m -u -n -i -- ls -la /tmp/ | grep -E "(kafka|kraft|control|ksqldb)"

# Restart failed pods
kubectl delete pod kafka-0 kafka-1 kafka-2 kraftcontroller-0 -n confluent

# Wait for pods to come back up
kubectl get pods -n confluent -w
```

**Prevention:**
Run `scripts/setup-pv-directories.sh` after every Docker Desktop restart.

**Production Note:**
This issue is specific to Docker Desktop local development. In production:
- Use cloud storage provisioners (AWS EBS, Azure Disk, GCE PD)
- Use distributed storage systems (Ceph, Portworx, OpenEBS)
- Directories persist automatically on worker nodes
- See [docs/STORAGE-PRODUCTION.md](docs/STORAGE-PRODUCTION.md) for details

#### 6. Kafka-2 Pod Crash Looping

**Check license error:**
```bash
kubectl logs kafka-2 -n confluent | grep -i license
```

**Solution:** Delete and redeploy entire platform (license issue resolves on fresh deployment)

### Verification Commands

```bash
# Check all services
kubectl get svc -n confluent

# Check Ingress status
kubectl get ingress -n confluent

# Test Control Center
curl -ksS https://controlcenter.psyncopate.ca:443

# Test broker connectivity
kcat -F config/kcat-ksqldb.config -L

# Check broker advertised listeners
kubectl exec -n confluent kafka-0 -- \
  cat /opt/confluentinc/etc/kafka/kafka.properties | grep advertised.listeners
```

## Documentation

**📚 [Complete Documentation Index](docs/README.md)** - Full documentation catalog with reading order and quick navigation

### Detailed Guides

- **⭐ [DATA-PERSISTENCE-SOLUTION.md](docs/DATA-PERSISTENCE-SOLUTION.md)**: **MUST READ** - Complete data persistence guide with tested recovery procedure
- **⭐ [TESTING-DATA-PERSISTENCE.md](docs/TESTING-DATA-PERSISTENCE.md)**: **Step-by-step testing guide** - Verify data persistence with hands-on test procedure
- **⭐ [STORAGE-PRODUCTION.md](docs/STORAGE-PRODUCTION.md)**: **Local vs Production Storage** - Why Docker Desktop needs manual setup and how production works
- **[ACCESS-GUIDE.md](docs/ACCESS-GUIDE.md)**: Complete guide for accessing all services with configuration examples
- **[TESTING-SUMMARY.md](docs/TESTING-SUMMARY.md)**: Testing results and verification steps
- **[ingress-setup.md](docs/ingress-setup.md)**: Detailed NGINX Ingress configuration
- **[dns-setup.md](docs/dns-setup.md)**: DNS configuration for local and production environments

### External Resources

- [Confluent for Kubernetes Documentation](https://docs.confluent.io/operator/current/overview.html)
- [Confluent Platform Documentation](https://docs.confluent.io/platform/current/overview.html)
- [NGINX Ingress Controller](https://kubernetes.github.io/ingress-nginx/)
- [kcat Documentation](https://github.com/edenhill/kcat)

## Monitoring and Operations

### Control Center

Access at: https://controlcenter.psyncopate.ca:443

Features:
- Cluster health monitoring
- Topic management
- Consumer group monitoring
- Schema Registry management
- ksqlDB query editor
- Connect connector management

### Metrics and Logging

**View logs:**
```bash
# Kafka broker logs
kubectl logs kafka-0 -n confluent -f

# Control Center logs
kubectl logs controlcenter-0 -n confluent -f
```

**Check metrics:**
```bash
# Pod resource usage
kubectl top pods -n confluent

# Kafka JMX metrics (via Control Center)
open https://controlcenter.psyncopate.ca:443
```

## Scaling

### Scale Kafka Brokers

**⚠️ Warning:** You cannot scale down a running cluster with data. Only scale up or delete and redeploy.

**Scale Up:**
```bash
# Edit confluent-platform.yaml
# Change: replicas: 3 → replicas: 5

kubectl apply -f manifests/confluent-platform.yaml
```

After scaling, add new broker DNS entries to:
1. `/etc/hosts`
2. `manifests/confluent-ingress.yaml`
3. Regenerate certificates with new broker DNS names

### Scale Other Components

Other components (Connect, ksqlDB, Schema Registry) can be scaled freely:
```bash
# Edit replicas in confluent-platform.yaml
kubectl apply -f manifests/confluent-platform.yaml
```

## Security Considerations

### Production Recommendations

1. **Use Proper CA**: Replace self-signed certificates with CA-signed certificates
2. **Enable RBAC**: Configure Kafka ACLs for authorization
3. **Network Policies**: Restrict pod-to-pod communication
4. **Secrets Management**: Use sealed secrets or external secrets operator
5. **TLS Version**: Enforce TLS 1.3 minimum
6. **Certificate Rotation**: Implement automated certificate renewal
7. **Audit Logging**: Enable audit logs in Control Center

### Current Security Features

- ✅ mTLS on all Kafka listeners
- ✅ SSL encryption for all components
- ✅ Separate certificates per component
- ✅ Principal mapping for client authentication
- ⚠️ Self-signed certificates (not for production)
- ⚠️ No RBAC/ACLs configured
- ⚠️ No network policies

## Maintenance

### Updating Confluent Platform

```bash
# Update to new version
helm repo update
helm upgrade confluent-operator confluentinc/confluent-for-kubernetes \
  --namespace confluent

# Update platform components
# Edit confluent-platform.yaml with new image tags
kubectl apply -f manifests/confluent-platform.yaml
```

### Certificate Renewal

```bash
# Regenerate certificates
cd scripts
./generate-certs.sh

# Delete old secrets
kubectl delete secret tls-kafka tls-connect tls-controlcenter \
  tls-ksqldb tls-schemaregistry tls-kafkarestproxy tls-kraftcontroller \
  -n confluent

# Recreate secrets (see step 3 in Quick Start)

# Restart pods to pick up new certificates
kubectl delete pods -n confluent --all
```

### Backup and Recovery

**Backup Topics:**
```bash
# Export topic configurations
kubectl get kafkatopic -n confluent -o yaml > topics-backup.yaml

# Backup data (use MirrorMaker or Kafka Connect)
```

**Backup Certificates:**
```bash
tar -czf certs-backup.tar.gz certs/
```

## Contributing

This is a practice/development environment. For production deployments:
1. Review security settings
2. Use proper CA-signed certificates
3. Implement RBAC and ACLs
4. Configure proper resource limits
5. Set up monitoring and alerting
6. Implement backup and disaster recovery

## License

This project uses Confluent Community License components. Refer to [Confluent's licensing](https://www.confluent.io/confluent-community-license) for details.

## Support

For issues with:
- **CFK Operator**: [Confluent Support](https://support.confluent.io)
- **This Setup**: Review troubleshooting section or documentation in `docs/`
- **Kubernetes**: [Kubernetes Documentation](https://kubernetes.io/docs/)

## Acknowledgments

- Confluent for Kubernetes Examples: https://github.com/confluentinc/confluent-kubernetes-examples
- NGINX Ingress Controller: https://kubernetes.github.io/ingress-nginx/
