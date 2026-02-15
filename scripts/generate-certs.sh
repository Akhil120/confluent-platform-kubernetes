#!/bin/bash

# Certificate generation script for Confluent Platform components
BASEDIR="/Users/akhilkondapaneni/Desktop/Fiserv/kafka-practice/certs"
CA_CERT="$BASEDIR/ca/ca-cert.pem"
CA_KEY="$BASEDIR/ca/ca-key.pem"
EXTERNAL_DOMAIN="psyncopate.ca"

# Function to generate component certificate with SANs including external DNS
generate_cert() {
    local component=$1
    local cn=$2
    local replicas=$3
    shift 3
    local external_dns_names=("$@")  # Remaining arguments are external DNS names
    local dir="$BASEDIR/$component"

    echo "Generating certificate for $component (CN=$cn) with SANs..."

    cd "$dir"

    # Generate private key
    openssl genrsa -out ${component}-server-key.pem 2048

    # Create OpenSSL config with SANs
    cat > ${component}-san.cnf <<EOF
[req]
distinguished_name = req_distinguished_name
req_extensions = v3_req
prompt = no

[req_distinguished_name]
CN = ${cn}
O = Confluent
C = US

[v3_req]
keyUsage = critical, digitalSignature, keyEncipherment
extendedKeyUsage = serverAuth, clientAuth
subjectAltName = @alt_names

[alt_names]
DNS.1 = ${cn}
DNS.2 = ${cn}.confluent.svc.cluster.local
DNS.3 = *.${cn}.confluent.svc.cluster.local
EOF

    # Add pod-specific DNS names for components with replicas
    local dns_index=4
    if [ "$replicas" -gt 0 ]; then
        for i in $(seq 0 $((replicas - 1))); do
            echo "DNS.${dns_index} = ${cn}-${i}.${cn}.confluent.svc.cluster.local" >> ${component}-san.cnf
            dns_index=$((dns_index + 1))
        done
    fi

    # Add external DNS names
    for ext_dns in "${external_dns_names[@]}"; do
        if [ -n "$ext_dns" ]; then
            echo "DNS.${dns_index} = ${ext_dns}" >> ${component}-san.cnf
            dns_index=$((dns_index + 1))
        fi
    done

    # Add localhost for testing
    echo "DNS.${dns_index} = localhost" >> ${component}-san.cnf
    echo "IP.1 = 127.0.0.1" >> ${component}-san.cnf

    # Generate certificate signing request with SANs
    openssl req -new -key ${component}-server-key.pem \
        -out ${component}-server.csr \
        -config ${component}-san.cnf

    # Sign certificate with CA and include SANs
    openssl x509 -req -in ${component}-server.csr \
        -CA "$CA_CERT" \
        -CAkey "$CA_KEY" \
        -CAcreateserial \
        -out ${component}-server.pem \
        -days 3650 \
        -sha256 \
        -extensions v3_req \
        -extfile ${component}-san.cnf

    # Create fullchain (server cert + CA cert)
    cat ${component}-server.pem "$CA_CERT" > fullchain.pem

    # Copy CA cert as cacerts.pem
    cp "$CA_CERT" cacerts.pem

    # Copy private key as privkey.pem
    cp ${component}-server-key.pem privkey.pem

    echo "✓ Certificate generated for $component with SANs"
    echo ""
}

# Generate certificates for all components with replica counts and external DNS
generate_cert "kraftcontroller" "kraftcontroller" 1
generate_cert "kafka" "kafka" 3 "kafka.$EXTERNAL_DOMAIN" "b0.$EXTERNAL_DOMAIN" "b1.$EXTERNAL_DOMAIN" "b2.$EXTERNAL_DOMAIN"
generate_cert "schema-registry" "schemaregistry" 1 "schemaregistry.$EXTERNAL_DOMAIN"
generate_cert "connect" "connect" 1 "connect.$EXTERNAL_DOMAIN"
generate_cert "kafka-rest-proxy" "kafkarestproxy" 1 "kafkarestproxy.$EXTERNAL_DOMAIN"
generate_cert "ksqldb" "ksqldb" 1 "ksqldb.$EXTERNAL_DOMAIN"
generate_cert "control-center" "controlcenter" 1 "controlcenter.$EXTERNAL_DOMAIN"

echo "All certificates generated successfully with SANs!"
echo ""
echo "Certificate structure:"
echo "  certs/"
echo "    ├── ca/                    (CA certificate and key)"
echo "    ├── kraftcontroller/       (CN=kraftcontroller, 1 replica)"
echo "    ├── kafka/                 (CN=kafka, 3 replicas)"
echo "    ├── schema-registry/       (CN=sr, 1 replica)"
echo "    ├── connect/               (CN=connect, 1 replica)"
echo "    ├── kafka-rest-proxy/      (CN=krp, 1 replica)"
echo "    ├── ksqldb/                (CN=ksql, 1 replica)"
echo "    └── control-center/        (CN=controlcenter, 1 replica)"