# File Integrity Monitoring (`AIDE`) Setup & Validation Guide

## Overview & Monitored Paths Matrix

AIDE (Advanced Intrusion Detection Environment) is deployed across all four infrastructure VMs to enforce cryptographic file integrity monitoring (`SHA-256` and `SHA-512` hashes plus POSIX metadata) over critical configuration files, cryptographic keys, and state databases.

| VM Hostname | IP Address | Monitored Services | Monitored Files & Directories | Git Repository Path |
| :--- | :--- | :--- | :--- | :--- |
| **`gw.corp.test`** | `10.0.1.1` | Perimeter Firewall (`nftables`) | `/etc/nftables.conf` | `GW/aide.conf` |
| **`dns.corp.test`** | `10.0.1.10` | Public Secondary DNS (`BIND 9`) | `/etc/bind`, `/var/cache/bind` | `DNS/aide.conf` |
| **`business.corp.test`** | `10.0.2.10` | PostgreSQL 18 & OpenSSH Server | `/etc/postgresql/18/main/postgresql.conf`, `/etc/postgresql/18/main/pg_hba.conf`, `/etc/postgresql/18/main/certs`, `/etc/ssh/sshd_config`, `/etc/ssh/ca/ssh_user_ca.pub`, `/etc/ssh/ssh_host_*_key*` | `Business/aide.conf` |
| **`trusted.corp.test`** | `10.0.3.10` | PKI / CA (`OpenSSL`), Hidden Primary DNS (`BIND 9`) & Host Firewall (`nftables`) | `/opt/pki/openssl.cnf`, `/opt/pki/index.txt`, `/opt/pki/serial`, `/opt/pki/crlnumber`, `/opt/pki/certs`, `/opt/pki/crl`, `/opt/pki/private`, `/etc/bind`, `/etc/nftables.conf` | `Trusted/aide.conf` |

---

## 1. Install AIDE Across All Infrastructure VMs

Run the following command on **`gw.corp.test`**, **`dns.corp.test`**, **`business.corp.test`**, and **`trusted.corp.test`**:

```bash
sudo apt update && sudo apt install -y aide
sudo aide --version
```

---

## 2. Configure & Initialize Baseline on Gateway (`gw.corp.test` — `10.0.1.1`)

1. Backup the default configuration and create **`/etc/aide/aide.conf`** monitoring the perimeter firewall ruleset (`/etc/nftables.conf`):
   ```bash
   sudo cp /etc/aide/aide.conf /etc/aide/aide.conf.orig 2>/dev/null || true

   sudo tee /etc/aide/aide.conf > /dev/null << 'EOF'
   # AIDE Configuration - gw.corp.test
   database_in=file:/var/lib/aide/aide.db
   database_out=file:/var/lib/aide/aide.db.new
   database_new=file:/var/lib/aide/aide.db.new
   gzip_dbout=yes

   # Integrity Rule: Permissions, Inode, Links, User, Group, Size, Timestamps, SHA-256 & SHA-512
   CORP_FIM = p+i+n+u+g+s+m+c+sha256+sha512

   # Monitored Perimeter Firewall Policy
   /etc/nftables.conf CORP_FIM
   EOF
   ```

2. Initialize the cryptographic baseline database, promote it to active, and verify clean status:
   ```bash
   sudo aide --config=/etc/aide/aide.conf --init
   sudo mv /var/lib/aide/aide.db.new /var/lib/aide/aide.db
   sudo chmod 600 /var/lib/aide/aide.db
   sudo aide --config=/etc/aide/aide.conf --check
   ```

---

## 3. Configure & Initialize Baseline on Public Secondary DNS (`dns.corp.test` — `10.0.1.10`)

1. Backup the default configuration and create **`/etc/aide/aide.conf`** monitoring BIND 9 configurations and the synchronized signed zone cache (`/etc/bind/`, `/var/cache/bind/`):
   ```bash
   sudo cp /etc/aide/aide.conf /etc/aide/aide.conf.orig 2>/dev/null || true

   sudo tee /etc/aide/aide.conf > /dev/null << 'EOF'
   # AIDE Configuration - dns.corp.test
   database_in=file:/var/lib/aide/aide.db
   database_out=file:/var/lib/aide/aide.db.new
   database_new=file:/var/lib/aide/aide.db.new
   gzip_dbout=yes

   # Integrity Rule: Permissions, Inode, Links, User, Group, Size, Timestamps, SHA-256 & SHA-512
   CORP_FIM = p+i+n+u+g+s+m+c+sha256+sha512

   # Monitored Authoritative DNS & Signed Zone Cache
   /etc/bind CORP_FIM
   /var/cache/bind CORP_FIM
   EOF
   ```

2. Initialize the cryptographic baseline database, promote it to active, and verify clean status:
   ```bash
   sudo aide --config=/etc/aide/aide.conf --init
   sudo mv /var/lib/aide/aide.db.new /var/lib/aide/aide.db
   sudo chmod 600 /var/lib/aide/aide.db
   sudo aide --config=/etc/aide/aide.conf --check
   ```
---

## 4. Configure & Initialize Baseline on Business/Support (`business.corp.test` — `10.0.2.10`)

1. Backup the default configuration and create **`/etc/aide/aide.conf`** monitoring PostgreSQL 18 (`postgresql.conf`, `pg_hba.conf`, `certs/`) and OpenSSH (`sshd_config`, `ssh_user_ca.pub`, host keys):
   ```bash
   sudo cp /etc/aide/aide.conf /etc/aide/aide.conf.orig 2>/dev/null || true

   sudo tee /etc/aide/aide.conf > /dev/null << 'EOF'
   # AIDE Configuration - business.corp.test
   database_in=file:/var/lib/aide/aide.db
   database_out=file:/var/lib/aide/aide.db.new
   database_new=file:/var/lib/aide/aide.db.new
   gzip_dbout=yes

   # Integrity Rule: Permissions, Inode, Links, User, Group, Size, Timestamps, SHA-256 & SHA-512
   CORP_FIM = p+i+n+u+g+s+m+c+sha256+sha512

   # PostgreSQL 18 Security Policies & TLS Certificates
   /etc/postgresql/18/main/postgresql.conf CORP_FIM
   /etc/postgresql/18/main/pg_hba.conf CORP_FIM
   /etc/postgresql/18/main/certs CORP_FIM

   # OpenSSH Hardening, CA Trust Anchor & Host Keys
   /etc/ssh/sshd_config CORP_FIM
   /etc/ssh/ca/ssh_user_ca.pub CORP_FIM
   /etc/ssh/ssh_host_ed25519_key CORP_FIM
   /etc/ssh/ssh_host_ed25519_key.pub CORP_FIM
   /etc/ssh/ssh_host_ecdsa_key CORP_FIM
   /etc/ssh/ssh_host_ecdsa_key.pub CORP_FIM
   /etc/ssh/ssh_host_rsa_key CORP_FIM
   /etc/ssh/ssh_host_rsa_key.pub CORP_FIM
   EOF
   ```

2. Initialize the cryptographic baseline database, promote it to active, and verify clean status:
   ```bash
   sudo aide --config=/etc/aide/aide.conf --init
   sudo mv /var/lib/aide/aide.db.new /var/lib/aide/aide.db
   sudo chmod 600 /var/lib/aide/aide.db
   sudo aide --config=/etc/aide/aide.conf --check
   ```
---

## 5. Configure & Initialize Baseline on Trusted Entity (`trusted.corp.test` — `10.0.3.10`)

1. Backup the default configuration and create **`/etc/aide/aide.conf`** monitoring the PKI/CA state & certificates (`/opt/pki/`), Hidden Primary DNS (`/etc/bind/`), and host firewall (`/etc/nftables.conf`):
   ```bash
   sudo cp /etc/aide/aide.conf /etc/aide/aide.conf.orig 2>/dev/null || true

   sudo tee /etc/aide/aide.conf > /dev/null << 'EOF'
   # AIDE Configuration - trusted.corp.test
   database_in=file:/var/lib/aide/aide.db
   database_out=file:/var/lib/aide/aide.db.new
   database_new=file:/var/lib/aide/aide.db.new
   gzip_dbout=yes

   # Integrity Rule: Permissions, Inode, Links, User, Group, Size, Timestamps, SHA-256 & SHA-512
   CORP_FIM = p+i+n+u+g+s+m+c+sha256+sha512

   # PKI / CA Configuration, State Databases, Certificates & CRL
   /opt/pki/openssl.cnf CORP_FIM
   /opt/pki/index.txt CORP_FIM
   /opt/pki/serial CORP_FIM
   /opt/pki/crlnumber CORP_FIM
   /opt/pki/certs CORP_FIM
   /opt/pki/crl CORP_FIM
   /opt/pki/private CORP_FIM

   # Hidden Primary DNS & DNSSEC Signing Keys
   /etc/bind CORP_FIM

   # Host-Based Defense-in-Depth Firewall
   /etc/nftables.conf CORP_FIM
   EOF
   ```

2. Initialize the cryptographic baseline database, promote it to active, and verify clean status:
   ```bash
   sudo aide --config=/etc/aide/aide.conf --init
   sudo mv /var/lib/aide/aide.db.new /var/lib/aide/aide.db
   sudo chmod 600 /var/lib/aide/aide.db
   sudo aide --config=/etc/aide/aide.conf --check
   ```
---

## 6. Validation Tests (Evidence for `T-INT-01`)

### 6.1 Verify Firewall Tamper Detection on Gateway (`gw.corp.test` — `10.0.1.1`)

1. Simulate an unauthorized rule modification in `/etc/nftables.conf` and run an integrity check:
   ```bash
   echo "# unauthorized firewall change" | sudo tee -a /etc/nftables.conf
   sudo aide --config=/etc/aide/aide.conf --check
   ```
- **Expected result:** `aide --check` exits with a non-zero code and flags `Changed entries: 1` for `/etc/nftables.conf`, reporting mismatches in `Size`, `Mtime`, `Ctime`, `SHA256`, and `SHA512`.

2. Restore `/etc/nftables.conf` and verify clean state:
   ```bash
   sudo sed -i '/# unauthorized firewall change/d' /etc/nftables.conf
   sudo aide --config=/etc/aide/aide.conf --check
   ```
- **Expected result:** Returns `aide --check` confirms that file size and cryptographic hashes (SHA256/SHA512) match the original baseline `(f = ... mc ...)`, flagging only the updated `Mtime/Ctime` timestamps from the restore operation.

---

### 6.2 Verify DNS Configuration Tamper Detection on Public Secondary (`dns.corp.test` — `10.0.1.10`)

1. Simulate an unauthorized modification in `/etc/bind/named.conf.options` and run an integrity check:
   ```bash
   echo "// unauthorized dns change" | sudo tee -a /etc/bind/named.conf.options
   sudo aide --config=/etc/aide/aide.conf --check
   ```
- **Expected result:** `aide --check` flags `Changed entries: 1` for `/etc/bind/named.conf.options` with `Size`, `Mtime`, `Ctime`, `SHA256`, and `SHA512` mismatches on /etc/bind/named.conf.options..

1. Restore `/etc/bind/named.conf.options` and verify clean state:
   ```bash
   sudo sed -i '/\/\/ unauthorized dns change/d' /etc/bind/named.conf.options
   sudo aide --config=/etc/aide/aide.conf --check
   ```
- **Expected result:** `aide --check` confirms that file size and cryptographic hashes `(SHA256/SHA512)`  match the original baseline `(f = ... mci..)`, flagging only the updated timestamps `(Mtime/Ctime)` and `inode` from the restore operation (plus updated timestamps on the parent `/etc/bind` directory).

---

### 6.3 Verify PostgreSQL & SSH Tamper Detection on Business (`business.corp.test` — `10.0.2.10`)

1. Simulate unauthorized modifications to both PostgreSQL (`pg_hba.conf`) and OpenSSH (`sshd_config`), then run an integrity check:
   ```bash
   echo "# unauthorized db change" | sudo tee -a /etc/postgresql/18/main/pg_hba.conf
   echo "# unauthorized ssh change" | sudo tee -a /etc/ssh/sshd_config
   sudo aide --config=/etc/aide/aide.conf --check
   ```
- **Expected result:** `aide --check` flags `Changed entries: 2` covering both `/etc/postgresql/18/main/pg_hba.conf` and `/etc/ssh/sshd_config`, detailing `Size`, `Mtime`, `Ctime`, `SHA256`, and `SHA512` mismatches for each file.

2. Restore both configuration files and verify clean state:
   ```bash
   sudo sed -i '/# unauthorized db change/d' /etc/postgresql/18/main/pg_hba.conf
   sudo sed -i '/# unauthorized ssh change/d' /etc/ssh/sshd_config
   sudo aide --config=/etc/aide/aide.conf --check
   ```
- **Expected result:**  `aide --check` confirms that file sizes and cryptographic hashes `(SHA256/SHA512)` match the original baseline for both `/etc/postgresql/18/main/pg_hba.conf` and `/etc/ssh/sshd_config` `(f = ... mci..)`, flagging only the updated timestamps `(Mtime/Ctime)` and `inodes` from the restore operation.

---

### 6.4 Verify PKI, Hidden Primary DNS & Host Firewall Tamper Detection on Trusted (`trusted.corp.test` — `10.0.3.10`)

1. Simulate an unauthorized modification to the PKI policy (`/opt/pki/openssl.cnf`) and run an integrity check:
   ```bash
   echo "# unauthorized pki change" | sudo tee -a /opt/pki/openssl.cnf
   sudo aide --config=/etc/aide/aide.conf --check
   ```
- **Expected result:** `aide --check` flags `Changed entries: 1` for `/opt/pki/openssl.cnf`, reporting `Size`, `Mtime`, `Ctime`, `SHA256`, and `SHA512` mismatches.

2. Restore `/opt/pki/openssl.cnf` and verify clean state:
   ```bash
   sudo sed -i '/# unauthorized pki change/d' /opt/pki/openssl.cnf
   sudo aide --config=/etc/aide/aide.conf --check
   ```
- **Expected result:** `aide --check` confirms that file size and cryptographic hashes `(SHA256/SHA512)` match the original baseline for `/opt/pki/openssl.cnf` `(f = ... mci..)`, flagging only the updated timestamps `(Mtime/Ctime)` and `inode` from the restore operation.