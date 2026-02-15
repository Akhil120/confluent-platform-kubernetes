# Documentation Index

This directory contains comprehensive documentation for the Confluent Platform deployment with static provisioning and data persistence.

## Quick Navigation

### Core Documentation (Start Here)

| Document | Purpose | Priority |
|----------|---------|----------|
| **[DATA-PERSISTENCE-SOLUTION.md](DATA-PERSISTENCE-SOLUTION.md)** | Complete guide to data persistence, recovery procedures, and why static provisioning requires manual intervention | ⭐ **MUST READ** |
| **[TESTING-DATA-PERSISTENCE.md](TESTING-DATA-PERSISTENCE.md)** | Step-by-step testing guide with 13 detailed steps to verify data persistence works correctly | ⭐ **MUST READ** |
| **[ACCESS-GUIDE.md](ACCESS-GUIDE.md)** | How to access all Confluent Platform services (Kafka, Control Center, Schema Registry, etc.) | Essential |

### Setup & Configuration

| Document | Purpose | When to Use |
|----------|---------|-------------|
| **[STORAGE-PRODUCTION.md](STORAGE-PRODUCTION.md)** | Storage differences between local (Docker Desktop) and production environments | **IMPORTANT** - Before production deployment |
| **[dns-setup.md](dns-setup.md)** | DNS configuration for local development and production environments | During initial setup |
| **[ingress-setup.md](ingress-setup.md)** | NGINX Ingress Controller setup with SSL passthrough for mTLS | During initial setup |
| **[hosts-entries.txt](hosts-entries.txt)** | Required `/etc/hosts` entries for local development | Quick reference |

### Testing & Verification

| Document | Purpose | When to Use |
|----------|---------|-------------|
| **[TESTING-SUMMARY.md](TESTING-SUMMARY.md)** | kcat connectivity testing results and verification steps | After deployment |
| **[TESTING-DATA-PERSISTENCE.md](TESTING-DATA-PERSISTENCE.md)** | Hands-on testing guide for data persistence with recovery procedure | After deployment / Before production |

## Document Summaries

### DATA-PERSISTENCE-SOLUTION.md ⭐
**The Real Fix for Data Persistence**

This is the most critical document to understand. It explains:
- Why Retain policy alone doesn't prevent data loss
- What actually happens when you delete a Kafka CR
- Why static provisioning requires manual intervention
- The complete tested recovery procedure (verified 2026-02-08)
- Best practices and production recommendations

**Key Takeaway**: Static provisioning preserves PVs but does NOT automatically recover data. You must manually clear claimRefs and pre-create PVCs with `volumeName` to recover data.

**Status**: ✅ Tested and verified working

### TESTING-DATA-PERSISTENCE.md ⭐
**Step-by-Step Testing Guide**

A hands-on guide that walks you through:
- 13 detailed steps from setup to data recovery
- Clear checkpoints and expected outputs
- Troubleshooting common issues (node ID mismatch, wrong bindings)
- Automation script for repeatable testing
- Verification that all 10 test messages persist after recovery

**Duration**: 15-20 minutes
**Status**: ✅ Complete testing procedure

### STORAGE-PRODUCTION.md
**Local vs Production Storage**

Critical document explaining:
- Why Docker Desktop requires manual directory creation
- How production storage works with dynamic provisioning
- StorageClass configuration for AWS, Azure, GCP
- On-premises storage options (Ceph, Portworx, OpenEBS)
- Migration path from local to production
- Troubleshooting storage issues

**Key Takeaway**: The manual PV directory setup is ONLY needed for Docker Desktop. Production environments use cloud storage provisioners that handle everything automatically.

### ACCESS-GUIDE.md
**Service Access & Configuration**

How to connect to all services:
- Kafka brokers (bootstrap and individual brokers)
- Control Center web UI
- Schema Registry API
- ksqlDB API
- Kafka Connect API
- REST Proxy API

Includes client configuration examples for:
- kcat
- Java applications
- Python applications
- Browser access (with certificate trust setup)

### TESTING-SUMMARY.md
**kcat Connectivity Testing**

Documents successful testing of:
- Cluster metadata discovery
- Topic creation via CRD
- Message production (5 messages)
- Message consumption (verified all 5 messages)
- Bootstrap service functionality
- Per-broker routing via SNI

### dns-setup.md
**DNS Configuration Guide**

Detailed guide for:
- Local development DNS (`/etc/hosts`)
- Production DNS (Route53, CloudDNS, Azure DNS)
- DNS propagation verification
- Troubleshooting DNS issues

### ingress-setup.md
**NGINX Ingress Setup**

Complete guide for:
- Installing NGINX Ingress Controller
- Enabling SSL passthrough (required for Kafka)
- Creating Ingress resources
- Per-broker routing with SNI
- Certificate configuration
- Troubleshooting Ingress issues

### hosts-entries.txt
**Quick Reference**

Copy-paste ready `/etc/hosts` entries for:
- Kafka bootstrap: `kafka.psyncopate.ca`
- Individual brokers: `b0.psyncopate.ca`, `b1.psyncopate.ca`, `b2.psyncopate.ca`
- Control Center: `controlcenter.psyncopate.ca`
- Schema Registry: `schemaregistry.psyncopate.ca`
- ksqlDB: `ksqldb.psyncopate.ca`
- Connect: `connect.psyncopate.ca`
- REST Proxy: `kafkarestproxy.psyncopate.ca`

## Reading Order for New Users

### First Time Setup
1. [dns-setup.md](dns-setup.md) - Set up DNS entries
2. [ingress-setup.md](ingress-setup.md) - Set up Ingress controller
3. Follow main [README.md](../README.md) for deployment
4. [ACCESS-GUIDE.md](ACCESS-GUIDE.md) - Access services
5. [TESTING-SUMMARY.md](TESTING-SUMMARY.md) - Verify connectivity

### Understanding Data Persistence (Critical!)
1. ⭐ [DATA-PERSISTENCE-SOLUTION.md](DATA-PERSISTENCE-SOLUTION.md) - Understand the problem and solution
2. ⭐ [TESTING-DATA-PERSISTENCE.md](TESTING-DATA-PERSISTENCE.md) - Test it yourself

### Production Preparation
1. ⭐ [STORAGE-PRODUCTION.md](STORAGE-PRODUCTION.md) - Understand local vs production storage
2. Review [DATA-PERSISTENCE-SOLUTION.md](DATA-PERSISTENCE-SOLUTION.md) "Production Considerations" section
3. Test recovery procedure with [TESTING-DATA-PERSISTENCE.md](TESTING-DATA-PERSISTENCE.md)
4. Implement monitoring and backups (covered in DATA-PERSISTENCE-SOLUTION.md)
5. Update DNS to production domains (see [dns-setup.md](dns-setup.md))
6. Replace self-signed certificates with CA-signed certificates

## Key Concepts Explained

### Static Provisioning
- **What**: Pre-creating PVs manually instead of dynamic provisioning
- **Why**: More control over PV lifecycle and bindings
- **Catch**: Does NOT automatically recover data after CR deletion
- **Docs**: [DATA-PERSISTENCE-SOLUTION.md](DATA-PERSISTENCE-SOLUTION.md)

### volumeName Field
- **What**: Field in PVC spec that forces binding to a specific PV
- **Why**: Prevents random PV binding that causes node ID mismatch errors
- **Critical**: Without this, Kafka brokers won't start after recovery
- **Docs**: [TESTING-DATA-PERSISTENCE.md](TESTING-DATA-PERSISTENCE.md) Step 10

### Retain Policy
- **What**: PV reclaim policy that preserves PV after PVC deletion
- **What it does**: Keeps PV in "Released" state instead of deleting it
- **What it doesn't do**: Automatically rebind PVs to new PVCs
- **Docs**: [DATA-PERSISTENCE-SOLUTION.md](DATA-PERSISTENCE-SOLUTION.md)

### Node ID Mismatch Error
- **Error**: "Stored node id X doesn't match previous node id Y"
- **Cause**: PVC bound to wrong PV (e.g., kafka-1 using kafka-2's data)
- **Solution**: Delete CR, clear claimRefs, pre-create PVCs with volumeName
- **Docs**: [TESTING-DATA-PERSISTENCE.md](TESTING-DATA-PERSISTENCE.md) "Troubleshooting"

### SSL Passthrough
- **What**: NGINX Ingress feature that passes SSL connection directly to backend
- **Why**: Required for Kafka mTLS and SNI-based routing
- **Config**: `nginx.ingress.kubernetes.io/ssl-passthrough: "true"`
- **Docs**: [ingress-setup.md](ingress-setup.md)

## Testing Status

| Test | Status | Document |
|------|--------|----------|
| Kafka connectivity (kcat) | ✅ Passed | [TESTING-SUMMARY.md](TESTING-SUMMARY.md) |
| Topic creation/management | ✅ Passed | [TESTING-SUMMARY.md](TESTING-SUMMARY.md) |
| Message produce/consume | ✅ Passed | [TESTING-SUMMARY.md](TESTING-SUMMARY.md) |
| Data persistence (CR deletion) | ✅ Passed | [TESTING-DATA-PERSISTENCE.md](TESTING-DATA-PERSISTENCE.md) |
| Manual recovery procedure | ✅ Passed | [TESTING-DATA-PERSISTENCE.md](TESTING-DATA-PERSISTENCE.md) |
| PV retention with Retain policy | ✅ Verified | [DATA-PERSISTENCE-SOLUTION.md](DATA-PERSISTENCE-SOLUTION.md) |
| volumeName forced binding | ✅ Verified | [TESTING-DATA-PERSISTENCE.md](TESTING-DATA-PERSISTENCE.md) |

**All tests verified on**: 2026-02-08
**Confluent Platform version**: 7.9.0
**Kubernetes version**: Docker Desktop

## Troubleshooting Quick Links

| Problem | Solution Document | Section |
|---------|-------------------|---------|
| Data lost after CR deletion | [DATA-PERSISTENCE-SOLUTION.md](DATA-PERSISTENCE-SOLUTION.md) | "Option 4: Manual PV Rebinding" |
| Node ID mismatch error | [TESTING-DATA-PERSISTENCE.md](TESTING-DATA-PERSISTENCE.md) | "Problem: Kafka pods won't start" |
| Cannot connect to Kafka | [ACCESS-GUIDE.md](ACCESS-GUIDE.md) | "Troubleshooting Connection Issues" |
| SSL handshake failures | [ingress-setup.md](ingress-setup.md) | "Troubleshooting SSL Issues" |
| DNS not resolving | [dns-setup.md](dns-setup.md) | "Verification and Troubleshooting" |
| PVCs stuck in Pending | [TESTING-DATA-PERSISTENCE.md](TESTING-DATA-PERSISTENCE.md) | "Problem: PVCs stuck in Pending" |

## Contributing to Documentation

When updating documentation:
1. Maintain consistent formatting across all docs
2. Include tested command examples with expected outputs
3. Add clear section headings for easy navigation
4. Update this index if adding new documents
5. Cross-reference related documents
6. Include troubleshooting sections
7. Mark test status and verification dates

## Related Files

- **Main README**: [../README.md](../README.md)
- **Manifests**: [../manifests/](../manifests/)
- **Configuration**: [../config/](../config/)
- **Certificates**: [../certs/](../certs/)

## Support

For issues not covered in this documentation:
- Check the [main README troubleshooting section](../README.md#troubleshooting)
- Review [Confluent official documentation](https://docs.confluent.io/operator/current/)
- Verify your setup matches the tested configuration (Confluent Platform 7.9.0, Docker Desktop Kubernetes)

## Document Metadata

| Document | Last Updated | Size | Status |
|----------|-------------|------|--------|
| DATA-PERSISTENCE-SOLUTION.md | 2026-02-08 | 12KB | ✅ Current |
| TESTING-DATA-PERSISTENCE.md | 2026-02-08 | 15KB | ✅ Current |
| ACCESS-GUIDE.md | 2026-02-08 | 8.5KB | ✅ Current |
| TESTING-SUMMARY.md | 2026-02-08 | 4.7KB | ✅ Current |
| dns-setup.md | 2026-02-08 | 9.3KB | ✅ Current |
| ingress-setup.md | 2026-02-08 | 11KB | ✅ Current |
| hosts-entries.txt | 2026-02-08 | <1KB | ✅ Current |
