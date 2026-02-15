# Kafka Testing Summary

## Overview
Successfully tested Kafka connectivity using kcat with mTLS authentication via ksqldb client certificates.

**Note**: For data persistence testing, see [TESTING-DATA-PERSISTENCE.md](TESTING-DATA-PERSISTENCE.md) which covers the complete data recovery procedure.

## What Was Fixed
1. **Bootstrap Service Issue**: The original `kafka` service was headless (ClusterIP: None), which prevented proper bootstrap connections through Ingress
2. **Solution**: Created a dedicated `kafka-bootstrap` service with a proper ClusterIP
3. **Ingress Update**: Updated `confluent-ingress.yaml` to use the new `kafka-bootstrap` service

## Files Created/Modified

### New Files
- `kafka-bootstrap-service.yaml` - Dedicated bootstrap service for Kafka
- `kcat-ksqldb.config` - kcat configuration using ksqldb client certificates
- `kafka-topic-test.yaml` - KafkaTopic CRD for declarative topic management

### Modified Files
- `confluent-ingress.yaml` - Updated to use `kafka-bootstrap` service

## Testing Results

### 1. Cluster Metadata Discovery
```bash
kcat -F config/kcat-ksqldb.config -L
```
**Result**: ✅ Successfully discovered all 3 brokers at external DNS names:
- broker 0 at b0.psyncopate.ca:443
- broker 1 at b1.psyncopate.ca:443
- broker 2 at b2.psyncopate.ca:443

### 2. Topic Creation via CRD
```bash
kubectl apply -f kafka-topic-test.yaml
```
**Result**: ✅ Successfully created topic with:
- Name: test-topic
- Partitions: 6
- Replication Factor: 3
- Status: CREATED
- All ISRs healthy (3/3)

### 3. Message Production
```bash
echo -e "message1\nmessage2\nmessage3\nmessage4\nmessage5" | kcat -F config/kcat-ksqldb.config -P -t test-topic
```
**Result**: ✅ Successfully produced 5 messages

### 4. Message Consumption
```bash
kcat -F config/kcat-ksqldb.config -C -t test-topic -o beginning -c 5
```
**Result**: ✅ Successfully consumed all 5 messages in order:
```
message1
message2
message3
message4
message5
```

## Security Configuration

### mTLS Authentication
- **Client Certificate**: ksqldb client certificate (`certs/ksqldb/fullchain.pem`)
- **Client Key**: ksqldb private key (`certs/ksqldb/privkey.pem`)
- **CA Certificate**: ConfluentCA certificate (`certs/ksqldb/cacerts.pem`)
- **Security Protocol**: SSL

### Certificate Verification
All SSL handshakes completed successfully with `Verify return code: 0 (ok)`

## kcat Configuration File

The `kcat-ksqldb.config` file contains:
```properties
bootstrap.servers=kafka.psyncopate.ca:443
security.protocol=ssl
ssl.ca.location=certs/ksqldb/cacerts.pem
ssl.certificate.location=certs/ksqldb/fullchain.pem
ssl.key.location=certs/ksqldb/privkey.pem
```

## Usage Examples

### List All Topics
```bash
kcat -F config/kcat-ksqldb.config -L
```

### List Specific Topic Metadata
```bash
kcat -F config/kcat-ksqldb.config -L -t <topic-name>
```

### Produce Messages (Interactive)
```bash
kcat -F config/kcat-ksqldb.config -P -t <topic-name>
```

### Produce Messages (From File)
```bash
cat messages.txt | kcat -F config/kcat-ksqldb.config -P -t <topic-name>
```

### Consume Messages (From Beginning)
```bash
kcat -F config/kcat-ksqldb.config -C -t <topic-name> -o beginning
```

### Consume Messages (Last N)
```bash
kcat -F config/kcat-ksqldb.config -C -t <topic-name> -o end -c 10
```

### Consume Messages (Continuous)
```bash
kcat -F config/kcat-ksqldb.config -C -t <topic-name> -o end
```

## Kubernetes Topic Management

### Create Topic via CRD
```yaml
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
```

```bash
kubectl apply -f my-topic.yaml
```

### List Topics
```bash
kubectl get kafkatopic -n confluent
```

### View Topic Details
```bash
kubectl describe kafkatopic <topic-name> -n confluent
```

### Delete Topic
```bash
kubectl delete kafkatopic <topic-name> -n confluent
```

## Next Steps

1. **Application Integration**: Use the same certificate configuration in your applications
2. **Monitoring**: Check topic metrics in Control Center at https://controlcenter.psyncopate.ca:443
3. **Schema Registry**: Test schema management for AVRO/Protobuf/JSON schemas
4. **Kafka Connect**: Test connectors for data integration
5. **ksqlDB**: Test stream processing queries

## Troubleshooting

### Connection Issues
- Verify DNS resolution: `nslookup kafka.psyncopate.ca`
- Test SSL connection: `openssl s_client -connect b0.psyncopate.ca:443 -servername b0.psyncopate.ca`
- Check Ingress: `kubectl get ingress -n confluent`
- Check Services: `kubectl get svc -n confluent`

### Certificate Issues
- Verify certificate SANs: `openssl x509 -in certs/kafka/fullchain.pem -noout -text | grep -A 10 "Subject Alternative Name"`
- Trust CA on macOS: `sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain certs/control-center/cacerts.pem`
