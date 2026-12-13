# Enterprise Security Infrastructure (`enterprise-sec-infra`)

Multi-subnet enterprise security infrastructure deployed across four virtualized Linux nodes, implementing network segmentation, custom PKI lifecycle management, encrypted services, and integrity monitoring.

## Architecture Overview

The infrastructure is segmented into three internal subnets routed through a central stateful gateway/firewall:

| Node | Hostname | Subnet | IP Address | Services / Role |
| :--- | :--- | :--- | :--- | :--- |
| **Gateway** | `gw.corp.test` | All (`10.0.1.0/24`, `10.0.2.0/24`, `10.0.3.0/24`) | `10.0.1.1`, `10.0.2.1`, `10.0.3.1` | Routing (`ip_forward`), Default-Deny Firewall (`nftables`) |
| **Public DMZ** | `dns.corp.test` | `net-dmz` (`10.0.1.0/24`) | `10.0.1.10` | Secondary Authoritative DNS (DNSSEC) |
| **Business** | `business.corp.test` | `net-business` (`10.0.2.0/24`) | `10.0.2.10` | PostgreSQL (TLS 1.3 + RBAC), Certificate-based SSH |
| **Trusted** | `trusted.corp.test` | `net-trusted` (`10.0.3.0/24`) | `10.0.3.10` | Root CA / PKI (CRL & OCSP), Hidden Primary DNS |

## Security Policies Implemented

* **Network Segmentation & Firewall:** Default-deny policy on `gw` allowing only explicitly required service ports (DNS UDP/TCP 53, SSH TCP 22, PostgreSQL/TLS TCP 5432, OCSP TCP 8888, Zone Transfers TCP 53).
* **PKI Lifecycle:** Restricted private key storage, certificate issuance, verification, and revocation via CRL and OCSP.
* **Database Security:** Encrypted transport (TLS 1.3), SCRAM-SHA-256 authentication, and Role-Based Access Control (RBAC).
* **SSH Hardening:** Certificate-based authentication and concurrent session limits.
* **DNS Security:** DNSSEC data authentication with hidden primary / public secondary zone transfer architecture.
* **Integrity Monitoring:** File integrity checking (AIDE with SHA-256/SHA-512) across all critical service and firewall configuration files.

## Repository Structure

```text
enterprise-sec-infra/
├── vms/
│   ├── GW/          # Gateway network setup & nftables rules
│   ├── DMZ/         # DMZ network setup & secondary DNS config
│   ├── Business/    # Business network setup, PostgreSQL & SSH configs
│   ├── Trusted/     # Trusted network setup, PKI scripts & primary DNS config
│   └── client       # External test client network setup
├── tests/           # Policy validation & performance benchmark scripts
├── docs/            # Documentation
└── README.md
```

Note: The tests/ directory contains only the performance benchmarks and automated resilience scripts; all remaining functional and policy verification commands are documented in the Markdown files located alongside each service's configuration inside vms/.
