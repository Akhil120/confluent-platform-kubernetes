# Confluent Platform mTLS Certificates

This directory contains all TLS certificates generated for mutual TLS (mTLS) authentication across your Confluent Platform deployment.

## Certificate Authority (CA)

**Location:** `ca/`

- `ca-cert.pem` - Root CA certificate (public)
- `ca-key.pem` - CA private key (keep secure!)
- Valid for: 10 years (3650 days)
- Subject: `/CN=ConfluentCA/O=Confluent/C=US`

## Component Certificates

Each component has its own certificate signed by the CA, with a unique Common Name (CN) that becomes its authentication principal.

### 1. KRaft Controller
**Location:** `kraftcontroller/`
**Principal:** `User:kraftcontroller`
**CN:** `kraftcontroller`

Files:
- `fullchain.pem` - Server certificate + CA certificate
- `cacerts.pem` - CA certificate only
- `privkey.pem` - Private key
- `kraftcontroller-server.pem` - Server certificate only
- `kraftcontroller-server-key.pem` - Private key (original)

### 2. Kafka
**Location:** `kafka/`
**Principal:** `User:kafka`
**CN:** `kafka`

Files:
- `fullchain.pem` - Server certificate + CA certificate
- `cacerts.pem` - CA certificate only
- `privkey.pem` - Private key
- `kafka-server.pem` - Server certificate only
- `kafka-server-key.pem` - Private key (original)

### 3. Schema Registry
**Location:** `schema-registry/`
**Principal:** `User:sr`
**CN:** `sr`

Files:
- `fullchain.pem` - Server certificate + CA certificate
- `cacerts.pem` - CA certificate only
- `privkey.pem` - Private key
- `schema-registry-server.pem` - Server certificate only
- `schema-registry-server-key.pem` - Private key (original)

### 4. Kafka Connect
**Location:** `connect/`
**Principal:** `User:connect`
**CN:** `connect`

Files:
- `fullchain.pem` - Server certificate + CA certificate
- `cacerts.pem` - CA certificate only
- `privkey.pem` - Private key
- `connect-server.pem` - Server certificate only
- `connect-server-key.pem` - Private key (original)

### 5. Kafka REST Proxy
**Location:** `kafka-rest-proxy/`
**Principal:** `User:krp`
**CN:** `krp`

Files:
- `fullchain.pem` - Server certificate + CA certificate
- `cacerts.pem` - CA certificate only
- `privkey.pem` - Private key
- `kafka-rest-proxy-server.pem` - Server certificate only
- `kafka-rest-proxy-server-key.pem` - Private key (original)

### 6. ksqlDB
**Location:** `ksqldb/`
**Principal:** `User:ksql`
**CN:** `ksql`

Files:
- `fullchain.pem` - Server certificate + CA certificate
- `cacerts.pem` - CA certificate only
- `privkey.pem` - Private key
- `ksqldb-server.pem` - Server certificate only
- `ksqldb-server-key.pem` - Private key (original)

### 7. Control Center
**Location:** `control-center/`
**Principal:** `User:controlcenter`
**CN:** `controlcenter`

Files:
- `fullchain.pem` - Server certificate + CA certificate
- `cacerts.pem` - CA certificate only
- `privkey.pem` - Private key
- `control-center-server.pem` - Server certificate only
- `control-center-server-key.pem` - Private key (original)

## Usage with Kubernetes

### Creating Kubernetes Secrets

For each component, create a secret in the `confluent` namespace:

```bash
# KRaft Controller
kubectl create secret generic tls-kraftcontroller \
  --from-file=fullchain.pem=certs/kraftcontroller/fullchain.pem \
  --from-file=cacerts.pem=certs/kraftcontroller/cacerts.pem \
  --from-file=privkey.pem=certs/kraftcontroller/privkey.pem \
  --namespace confluent

# Kafka
kubectl create secret generic tls-kafka \
  --from-file=fullchain.pem=certs/kafka/fullchain.pem \
  --from-file=cacerts.pem=certs/kafka/cacerts.pem \
  --from-file=privkey.pem=certs/kafka/privkey.pem \
  --namespace confluent

# Schema Registry
kubectl create secret generic tls-schemaregistry \
  --from-file=fullchain.pem=certs/schema-registry/fullchain.pem \
  --from-file=cacerts.pem=certs/schema-registry/cacerts.pem \
  --from-file=privkey.pem=certs/schema-registry/privkey.pem \
  --namespace confluent

# Connect
kubectl create secret generic tls-connect \
  --from-file=fullchain.pem=certs/connect/fullchain.pem \
  --from-file=cacerts.pem=certs/connect/cacerts.pem \
  --from-file=privkey.pem=certs/connect/privkey.pem \
  --namespace confluent

# Kafka REST Proxy
kubectl create secret generic tls-kafkarestproxy \
  --from-file=fullchain.pem=certs/kafka-rest-proxy/fullchain.pem \
  --from-file=cacerts.pem=certs/kafka-rest-proxy/cacerts.pem \
  --from-file=privkey.pem=certs/kafka-rest-proxy/privkey.pem \
  --namespace confluent

# ksqlDB
kubectl create secret generic tls-ksqldb \
  --from-file=fullchain.pem=certs/ksqldb/fullchain.pem \
  --from-file=cacerts.pem=certs/ksqldb/cacerts.pem \
  --from-file=privkey.pem=certs/ksqldb/privkey.pem \
  --namespace confluent

# Control Center
kubectl create secret generic tls-controlcenter \
  --from-file=fullchain.pem=certs/control-center/fullchain.pem \
  --from-file=cacerts.pem=certs/control-center/cacerts.pem \
  --from-file=privkey.pem=certs/control-center/privkey.pem \
  --namespace confluent
```

## Certificate Details

- **Algorithm:** RSA 2048-bit
- **Signature:** SHA-256
- **Validity:** 10 years (3650 days)
- **Organization:** Confluent
- **Country:** US

## Principal Mapping

The Kafka configuration uses this principal mapping rule:
```
RULE:^CN=([a-zA-Z0-9]*).*$/$1/
```

This extracts the CN from the certificate and prefixes it with "User:":
- Certificate `CN=kraftcontroller` → Principal `User:kraftcontroller`
- Certificate `CN=kafka` → Principal `User:kafka`
- Certificate `CN=sr` → Principal `User:sr`
- Certificate `CN=connect` → Principal `User:connect`
- Certificate `CN=krp` → Principal `User:krp`
- Certificate `CN=ksql` → Principal `User:ksql`
- Certificate `CN=controlcenter` → Principal `User:controlcenter`

## Security Notes

1. **Keep CA private key secure:** The `ca/ca-key.pem` file can sign new certificates. Protect it carefully.
2. **Private keys:** All `privkey.pem` and `*-key.pem` files should be kept secure and never committed to version control.
3. **Rotation:** These certificates are valid for 10 years. Plan for rotation before expiry.
4. **Backup:** Keep a secure backup of all certificates and keys.

## Regenerating Certificates

To regenerate all certificates, run:
```bash
./generate-certs.sh
```

This will recreate all component certificates while preserving the CA.

## Next Steps

1. Create Kubernetes secrets using the commands above
2. Update your `confluent-platform.yaml` to reference these secrets
3. Configure mTLS authentication for each component
4. Set up Kafka ACLs for each principal
5. Deploy the platform

## Certificate Verification

Verify a certificate:
```bash
openssl x509 -in certs/kafka/kafka-server.pem -text -noout
```

Verify certificate chain:
```bash
openssl verify -CAfile certs/ca/ca-cert.pem certs/kafka/kafka-server.pem
```
