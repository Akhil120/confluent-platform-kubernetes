# Quick Reference Guide

## Common Commands

### Storage Protection

```bash
# Protect all Kafka storage volumes
cd scripts && ./protect-storage.sh

# Check PV reclaim policies
kubectl get pv -o custom-columns=NAME:.metadata.name,RECLAIM:.spec.persistentVolumeReclaimPolicy,CLAIM:.spec.claimRef.name

# Check storage classes
kubectl get storageclass

# Manually protect a PV
kubectl patch pv <pv-name> -p '{"spec":{"persistentVolumeReclaimPolicy":"Retain"}}'

# List all PVCs
kubectl get pvc -n confluent
```

### Cluster Status

```bash
# Check all pods
kubectl get pods -n confluent

# Check services
kubectl get svc -n confluent

# Check ingress
kubectl get ingress -n confluent

# View pod logs
kubectl logs <pod-name> -n confluent -f
```

### Certificate Operations

```bash
# Regenerate all certificates
cd scripts && ./generate-certs.sh

# Verify certificate SANs
openssl x509 -in certs/kafka/fullchain.pem -noout -text | grep -A 10 "Subject Alternative Name"

# Test SSL connection
openssl s_client -connect b0.psyncopate.ca:443 -servername b0.psyncopate.ca < /dev/null
```

### Kafka Operations with kcat

```bash
# List cluster metadata
kcat -F config/kcat-ksqldb.config -L

# List specific topic
kcat -F config/kcat-ksqldb.config -L -t <topic-name>

# Produce messages (interactive)
kcat -F config/kcat-ksqldb.config -P -t <topic-name>

# Produce from echo
echo "message" | kcat -F config/kcat-ksqldb.config -P -t <topic-name>

# Consume from beginning
kcat -F config/kcat-ksqldb.config -C -t <topic-name> -o beginning

# Consume last 10 messages
kcat -F config/kcat-ksqldb.config -C -t <topic-name> -o end -c 10

# Consume continuous (tail -f style)
kcat -F config/kcat-ksqldb.config -C -t <topic-name> -o end
```

### Topic Management (CRD)

```bash
# Create topic
kubectl apply -f manifests/kafka-topic-test.yaml

# List topics
kubectl get kafkatopic -n confluent

# Describe topic
kubectl describe kafkatopic <topic-name> -n confluent

# Delete topic
kubectl delete kafkatopic <topic-name> -n confluent
```

### Deployment Operations

```bash
# Apply platform changes
kubectl apply -f manifests/confluent-platform.yaml

# Restart all pods
kubectl delete pods -n confluent --all

# Restart specific pod
kubectl delete pod <pod-name> -n confluent

# Delete and redeploy entire platform
kubectl delete -f manifests/confluent-platform.yaml
kubectl apply -f manifests/confluent-platform.yaml
```

### Secret Management

```bash
# List secrets
kubectl get secrets -n confluent

# Delete all TLS secrets
kubectl delete secret tls-kafka tls-connect tls-controlcenter \
  tls-ksqldb tls-schemaregistry tls-kafkarestproxy tls-kraftcontroller \
  -n confluent

# Recreate secret (example for kafka)
kubectl create secret generic tls-kafka \
  --from-file=fullchain.pem=certs/kafka/fullchain.pem \
  --from-file=cacerts.pem=certs/kafka/cacerts.pem \
  --from-file=privkey.pem=certs/kafka/privkey.pem \
  --namespace confluent
```

### Connectivity Testing

```bash
# Run full connectivity test
cd scripts && ./verify-connectivity.sh

# Test Control Center
curl -ksS https://controlcenter.psyncopate.ca:443

# Test Schema Registry
curl -ksS https://schemaregistry.psyncopate.ca:443

# Test ksqlDB
curl -ksS https://ksqldb.psyncopate.ca:443/info

# Check broker advertised listeners
kubectl exec -n confluent kafka-0 -- \
  cat /opt/confluentinc/etc/kafka/kafka.properties | grep advertised.listeners
```

### DNS and Network

```bash
# Update /etc/hosts
cd scripts && sudo ./update-hosts.sh

# Verify DNS resolution
nslookup kafka.psyncopate.ca
nslookup b0.psyncopate.ca

# Port forward (alternative access)
kubectl port-forward -n confluent kafka-0 9092:9092
kubectl port-forward -n confluent controlcenter-0 9021:9021
```

### Ingress Operations

```bash
# Apply ingress changes
kubectl apply -f manifests/confluent-ingress.yaml

# Describe ingress
kubectl describe ingress confluent-ingress -n confluent

# Check NGINX Ingress Controller
kubectl get pods -n ingress-nginx

# View NGINX logs
kubectl logs -n ingress-nginx -l app.kubernetes.io/component=controller -f
```

### Troubleshooting

```bash
# Get events
kubectl get events -n confluent --sort-by='.lastTimestamp'

# Describe pod for errors
kubectl describe pod <pod-name> -n confluent

# Check resource usage
kubectl top pods -n confluent
kubectl top nodes

# Get pod YAML
kubectl get pod <pod-name> -n confluent -o yaml

# Execute command in pod
kubectl exec -it <pod-name> -n confluent -- /bin/bash
```

## Service URLs

| Service | URL | Port |
|---------|-----|------|
| Kafka Bootstrap | https://kafka.psyncopate.ca | 443 |
| Kafka Broker 0 | https://b0.psyncopate.ca | 443 |
| Kafka Broker 1 | https://b1.psyncopate.ca | 443 |
| Kafka Broker 2 | https://b2.psyncopate.ca | 443 |
| Control Center | https://controlcenter.psyncopate.ca | 443 |
| Schema Registry | https://schemaregistry.psyncopate.ca | 443 |
| ksqlDB | https://ksqldb.psyncopate.ca | 443 |
| Kafka Connect | https://connect.psyncopate.ca | 443 |
| REST Proxy | https://kafkarestproxy.psyncopate.ca | 443 |

## File Locations

| Type | Location |
|------|----------|
| Certificates | `certs/<component>/` |
| Kubernetes Manifests | `manifests/` |
| Scripts | `scripts/` |
| Configuration | `config/` |
| Documentation | `docs/` |

## Environment Variables for Scripts

```bash
# Set these if you want to customize domains
export EXTERNAL_DOMAIN="yourdomain.com"
export NAMESPACE="confluent"
```

## Quick Deploy Steps

1. Install CFK operator: `helm upgrade --install confluent-operator confluentinc/confluent-for-kubernetes -n confluent --create-namespace`
2. Generate certs: `cd scripts && ./generate-certs.sh`
3. Create secrets (see README.md step 3)
4. Install NGINX: `helm upgrade --install ingress-nginx ingress-nginx --repo https://kubernetes.github.io/ingress-nginx -n ingress-nginx --create-namespace --set controller.extraArgs.enable-ssl-passthrough=true`
5. Deploy platform: `kubectl apply -f manifests/confluent-platform.yaml`
6. Create bootstrap: `kubectl apply -f manifests/kafka-bootstrap-service.yaml`
7. Apply ingress: `kubectl apply -f manifests/confluent-ingress.yaml`
8. Update DNS: `cd scripts && sudo ./update-hosts.sh`
9. Wait for ready: `kubectl get pods -n confluent -w`
10. Access: `open https://controlcenter.psyncopate.ca:443`

## Emergency Recovery

```bash
# Complete teardown
helm uninstall confluent-operator -n confluent
kubectl delete namespace confluent
kubectl delete namespace ingress-nginx

# Fresh install
# Run Quick Deploy Steps 1-10
```
