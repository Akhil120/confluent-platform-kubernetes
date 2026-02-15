# Kafka Static Host-Based Routing with NGINX Ingress

## Overview

This document explains the NGINX Ingress Controller setup for exposing Kafka brokers externally using static host-based routing with SSL passthrough.

## Architecture

```
Client (with mTLS cert)
    ↓
b0.psyncopate.ca:443 → NGINX Ingress Controller (localhost:443)
                           ↓ SSL Passthrough (no decryption)
                           kafka-0-internal.confluent:9092 → Kafka Broker 0
```

### Why SSL Passthrough?

- **mTLS Requirement**: Kafka is configured with mutual TLS authentication
- **End-to-End Encryption**: SSL passthrough ensures the TLS connection goes directly to Kafka
- **Certificate Validation**: Kafka validates the client certificate, not the Ingress

## Installation Steps

### 1. Install NGINX Ingress Controller

```bash
kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.11.2/deploy/static/provider/cloud/deploy.yaml
```

**What this creates:**
- Namespace: `ingress-nginx`
- Deployment: `ingress-nginx-controller`
- Service: `ingress-nginx-controller` (LoadBalancer type)
  - Port 80 (HTTP)
  - Port 443 (HTTPS)

### 2. Enable SSL Passthrough

```bash
kubectl patch deployment ingress-nginx-controller -n ingress-nginx \
  --type='json' \
  -p='[{"op": "add", "path": "/spec/template/spec/containers/0/args/-", "value": "--enable-ssl-passthrough"}]'
```

**Why this is required:**
- By default, NGINX Ingress terminates TLS and decrypts traffic
- SSL passthrough mode forwards encrypted traffic directly to the backend
- Required for Kafka's mTLS authentication to work

### 3. Verify Installation

```bash
# Check NGINX controller is running
kubectl get pods -n ingress-nginx -l app.kubernetes.io/component=controller

# Check the service has external IP
kubectl get svc -n ingress-nginx ingress-nginx-controller
```

**Expected output:**
```
NAME                       TYPE           EXTERNAL-IP   PORT(S)
ingress-nginx-controller   LoadBalancer   localhost     80:xxxxx/TCP,443:xxxxx/TCP
```

## Kafka Configuration

### External Access Configuration

In `confluent-platform.yaml`:

```yaml
spec:
  listeners:
    external:
      authentication:
        type: mtls
        principalMappingRules:
          - RULE:.*CN=([a-zA-Z0-9]*).*/$1/
      tls:
        enabled: true
      externalAccess:
        type: staticForHostBasedRouting
        staticForHostBasedRouting:
          domain: psyncopate.ca
          port: 443
```

**Configuration explained:**
- `type: staticForHostBasedRouting` - Uses host-based routing (not LoadBalancer)
- `domain: psyncopate.ca` - Base domain for broker hostnames
- `port: 443` - HTTPS port for all external connections
- Default broker prefix is `b` (can be customized with `brokerPrefix`)

### Advertised Listeners

Kafka brokers will advertise:
- **Broker 0**: `b0.psyncopate.ca:443`
- **Broker 1**: `b1.psyncopate.ca:443`
- **Broker 2**: `b2.psyncopate.ca:443`

You can verify with:
```bash
kubectl exec -n confluent kafka-0 -- cat /opt/confluentinc/etc/kafka/kafka.properties | grep advertised.listeners
```

## Ingress Resources

### Created Ingress Objects

Three Ingress resources were created, one per Kafka broker:

#### Kafka Broker 0 Ingress
```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: kafka-0-ingress
  namespace: confluent
  annotations:
    nginx.ingress.kubernetes.io/ssl-passthrough: "true"
    nginx.ingress.kubernetes.io/backend-protocol: "HTTPS"
spec:
  ingressClassName: nginx
  rules:
  - host: b0.psyncopate.ca
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: kafka-0-internal
            port:
              number: 9092
```

#### Kafka Broker 1 Ingress
```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: kafka-1-ingress
  namespace: confluent
  annotations:
    nginx.ingress.kubernetes.io/ssl-passthrough: "true"
    nginx.ingress.kubernetes.io/backend-protocol: "HTTPS"
spec:
  ingressClassName: nginx
  rules:
  - host: b1.psyncopate.ca
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: kafka-1-internal
            port:
              number: 9092
```

#### Kafka Broker 2 Ingress
```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: kafka-2-ingress
  namespace: confluent
  annotations:
    nginx.ingress.kubernetes.io/ssl-passthrough: "true"
    nginx.ingress.kubernetes.io/backend-protocol: "HTTPS"
spec:
  ingressClassName: nginx
  rules:
  - host: b2.psyncopate.ca
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: kafka-2-internal
            port:
              number: 9092
```

### Key Annotations

- **`nginx.ingress.kubernetes.io/ssl-passthrough: "true"`**
  - Enables SSL passthrough mode
  - Traffic is NOT decrypted by NGINX
  - TLS handshake happens directly with Kafka broker

- **`nginx.ingress.kubernetes.io/backend-protocol: "HTTPS"`**
  - Indicates the backend service uses HTTPS
  - NGINX knows to handle this as encrypted traffic

### Verify Ingress Resources

```bash
# List all Ingress resources
kubectl get ingress -n confluent

# Describe specific Ingress
kubectl describe ingress kafka-0-ingress -n confluent
```

## Traffic Flow

### Step-by-Step Connection

1. **Client initiates connection** to `b0.psyncopate.ca:443`

2. **DNS resolution** (requires /etc/hosts or DNS server)
   - `b0.psyncopate.ca` → `127.0.0.1` (for local Docker Desktop)
   - Or → External IP of NGINX Ingress Controller (for bare metal)

3. **NGINX Ingress receives encrypted connection**
   - Checks SNI (Server Name Indication) in TLS ClientHello
   - SNI contains `b0.psyncopate.ca`

4. **Route based on SNI hostname**
   - Matches Ingress rule for `b0.psyncopate.ca`
   - Routes to backend: `kafka-0-internal.confluent:9092`

5. **SSL Passthrough**
   - NGINX forwards encrypted TLS traffic without decryption
   - TCP proxy mode

6. **Kafka broker receives connection**
   - Kafka performs TLS handshake
   - Validates client certificate (mTLS)
   - Connection established

## Services Created

### Internal Services (created by CFK)

```bash
kubectl get svc -n confluent | grep kafka
```

```
kafka                     ClusterIP   None           <none>     9074/TCP,9092/TCP,...
kafka-0-internal          ClusterIP   10.x.x.x       <none>     9074/TCP,9092/TCP,...
kafka-1-internal          ClusterIP   10.x.x.x       <none>     9074/TCP,9092/TCP,...
kafka-2-internal          ClusterIP   10.x.x.x       <none>     9074/TCP,9092/TCP,...
```

### Service Ports

- **9071**: INTERNAL listener (mTLS)
- **9072**: REPLICATION listener (mTLS, inter-broker)
- **9092**: EXTERNAL listener (mTLS, via Ingress)
- **8090**: Kafka REST API
- **9074**: Controller port (KRaft mode)

## Comparison: LoadBalancer vs Static Host-Based

### Previous LoadBalancer Configuration (Issues)

```yaml
externalAccess:
  type: loadBalancer
  loadBalancer:
    domain: psyncopate.ca
```

**What it created:**
- 4 LoadBalancer services (N+1 for 3 brokers)
- kafka-0-lb, kafka-1-lb, kafka-2-lb, kafka-bootstrap-lb
- Required 4 external IPs
- **Problem**: Docker Desktop only supports 1 LoadBalancer

**Status:**
```
kafka-0-lb              LoadBalancer   localhost     ✓
kafka-1-lb              LoadBalancer   <pending>     ✗
kafka-2-lb              LoadBalancer   <pending>     ✗
kafka-bootstrap-lb      LoadBalancer   <pending>     ✗
```

### Current Static Host-Based Configuration

```yaml
externalAccess:
  type: staticForHostBasedRouting
  staticForHostBasedRouting:
    domain: psyncopate.ca
    port: 443
```

**What it creates:**
- NO LoadBalancer services
- Uses existing ClusterIP services
- 3 Ingress resources (one per broker)
- **Benefits**:
  - Single external IP (NGINX Ingress Controller)
  - Works on Docker Desktop
  - More suitable for bare metal environments

## Next Steps: DNS Configuration

For clients to connect, they need DNS resolution:

### Option 1: /etc/hosts (Local Testing)
Add entries mapping broker hostnames to NGINX Ingress IP

### Option 2: DNS Server (Production)
Configure DNS records:
```
b0.psyncopate.ca  A  <ingress-external-ip>
b1.psyncopate.ca  A  <ingress-external-ip>
b2.psyncopate.ca  A  <ingress-external-ip>
```

### Option 3: Wildcard DNS (Simplest for Production)
```
*.psyncopate.ca   A  <ingress-external-ip>
```

## Troubleshooting

### Check NGINX Controller Logs
```bash
kubectl logs -n ingress-nginx deployment/ingress-nginx-controller --tail=100
```

### Check SSL Passthrough is Enabled
```bash
kubectl get deployment ingress-nginx-controller -n ingress-nginx -o yaml | grep ssl-passthrough
```

Should show: `--enable-ssl-passthrough`

### Test Connection to Ingress
```bash
# Test if NGINX is listening on 443
curl -k https://localhost:443
```

### Verify Kafka Advertised Listeners
```bash
kubectl exec -n confluent kafka-0 -- cat /opt/confluentinc/etc/kafka/kafka.properties | grep advertised.listeners
```

Expected output:
```
advertised.listeners=EXTERNAL://b0.psyncopate.ca:443,INTERNAL://kafka-0.kafka.confluent.svc.cluster.local:9071,REPLICATION://kafka-0.kafka.confluent.svc.cluster.local:9072
```

### Check Ingress Status
```bash
kubectl get ingress -n confluent -o wide
kubectl describe ingress kafka-0-ingress -n confluent
```

### Debug SSL Handshake
```bash
# Test SSL connection (requires DNS or /etc/hosts configured)
openssl s_client -connect b0.psyncopate.ca:443 -servername b0.psyncopate.ca
```

## Production Considerations

### For Bare Metal Deployment

1. **External IP**: NGINX Ingress LoadBalancer will get an actual external IP from MetalLB or cloud provider

2. **Real DNS**: Configure proper DNS records pointing to the external IP

3. **Firewall Rules**: Ensure port 443 is open for external traffic

4. **Certificate Management**:
   - Kafka certificates must include all broker hostnames in SANs
   - Client certificates must be signed by the CA that Kafka trusts

5. **High Availability**:
   - Deploy multiple NGINX Ingress Controller replicas
   - Use external load balancer for NGINX Ingress Controller

## File Reference

- **Kafka Configuration**: `confluent-platform.yaml`
- **Ingress Resources**: Created via kubectl (can be exported with `kubectl get ingress -n confluent -o yaml`)
- **Certificates**: `/Users/akhilkondapaneni/Desktop/Fiserv/kafka-practice/certs/kafka/`

## Summary

✅ NGINX Ingress Controller installed with SSL passthrough
✅ Kafka configured for static host-based routing
✅ 3 Ingress resources created (one per broker)
✅ All brokers advertising correct external hostnames
⏳ DNS configuration needed (next step)

## Commands Quick Reference

```bash
# Check NGINX Ingress
kubectl get pods -n ingress-nginx
kubectl get svc -n ingress-nginx

# Check Kafka pods and services
kubectl get pods -n confluent -l app=kafka
kubectl get svc -n confluent | grep kafka

# Check Ingress resources
kubectl get ingress -n confluent
kubectl describe ingress kafka-0-ingress -n confluent

# View Kafka configuration
kubectl exec -n confluent kafka-0 -- cat /opt/confluentinc/etc/kafka/kafka.properties | grep advertised

# Test connectivity (after DNS setup)
openssl s_client -connect b0.psyncopate.ca:443 -servername b0.psyncopate.ca
```