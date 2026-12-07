# Firewall (`nftables`) Setup & Validation Guide

## 1. Apply Configuration on Gateway (`gw.corp.test`)

1. Install `nftables` and ensure IPv4 forwarding is active:
   ```bash
   sudo apt update && sudo apt install -y nftables
   sudo sysctl -w net.ipv4.ip_forward=1
   ```
2. Place the Gateway ruleset in **`/etc/nftables.conf`** (tracked in Git at `GW/nftables.conf`).
3. Validate syntax, enable on boot, and apply the ruleset:
   ```bash
   sudo nft -c -f /etc/nftables.conf
   sudo systemctl enable --now nftables
   sudo systemctl restart nftables
   sudo nft list ruleset
   ```

---

## 2. Apply Host Hardening on Trusted Entity (`trusted.corp.test`)

1. Install `nftables`:
   ```bash
   sudo apt update && sudo apt install -y nftables
   ```
2. Place the Trusted host ruleset in **`/etc/nftables.conf`** (tracked in Git at `Trusted/nftables.conf`).
3. Validate syntax, enable on boot, and apply the ruleset:
   ```bash
   sudo nft -c -f /etc/nftables.conf
   sudo systemctl enable --now nftables
   sudo systemctl restart nftables
   sudo nft list ruleset
   ```

---

## 3. Validation Tests (Evidence for `T-FW-01`)

### 3.1 Verify Default-Deny & Allowed Ports from External Client (`VM 5` — `192.168.1.x`)

Run a port scan across all three internal segments:
```bash
nmap -Pn -p 22,53,80,443,5432,8888 10.0.1.10 10.0.2.10 10.0.3.10
```
- **Expected result:**
  - `10.0.1.10` (`dns`): only `53/tcp` is `open` (all other ports `filtered`).
  - `10.0.2.10` (`business`): only `22/tcp` and `5432/tcp` are `open` (all other ports `filtered`).
  - `10.0.3.10` (`trusted`): all ports are `filtered` (completely unreachable from external clients).

### 3.2 Verify Authorized End-to-End Flows Still Work

1. **External DNSSEC Query (`VM 5` $\rightarrow$ `10.0.1.10:53`):**
   ```bash
   dig @10.0.1.10 trusted.corp.test A +dnssec
   ```
   - **Expected result:** `status: NOERROR` with `RRSIG` returned.

2. **External SSH & PostgreSQL Reachability (`VM 5` $\rightarrow$ `10.0.2.10:22,5432`):**
   ```bash
   nc -zv 10.0.2.10 22 5432
   ```
   - **Expected result:** Both connections succeed (`open`).

3. **Internal OCSP Query (`business` `10.0.2.10` $\rightarrow$ `trusted` `10.0.3.10:8888`):**
   ```bash
   openssl ocsp -CAfile /etc/postgresql/18/main/certs/ca.crt -url http://10.0.3.10:8888 -issuer /etc/postgresql/18/main/certs/ca.crt -cert /etc/postgresql/18/main/certs/db.crt
   ```
   - **Expected result:** Returns `db.crt: good`.

### 3.3 Verify Application-Layer Service Hardening (`client` `192.168.1.232` $\rightarrow$ `business` `10.0.2.10`)

1. **SSH Certificate Authentication & Hardening Enforcement (`client` $\rightarrow$ `10.0.2.10:22`):**
   ```bash
   ssh -i ~/.ssh/id_ed25519_corp kali@10.0.2.10 "hostname"
   ssh -o PubkeyAuthentication=no kali@10.0.2.10
   ssh root@10.0.2.10
   ```
   - **Expected result:** `ssh -i ~/.ssh/id_ed25519_corp kali@10.0.2.10 "hostname"` authenticates via the SSH CA certificate (`id_ed25519_corp-cert.pub`) and returns `business.corp.test`; both password-only (`PubkeyAuthentication=no`) and `root` login attempts are rejected with `Permission denied (publickey)`.
  
2. **PostgreSQL TLS 1.3 & Defense-in-Depth Enforcement (`10.0.2.10:5432`):**
   - **External Client (`client` `192.168.1.232` $\rightarrow$ `10.0.2.10:5432`):**
     ```bash
     psql "host=10.0.2.10 dbname=corpdb user=news_reader sslmode=verify-full sslrootcert=/home/kali/Desktop/CC/ca.crt" -c "SELECT * FROM news;"
     ```
     - **Expected result:** `nftables` forwards the TCP/5432 packet and TLS 1.3 validates the server certificate, but PostgreSQL rejects the external IP via `pg_hba.conf` (`FATAL: no pg_hba.conf entry for host "192.168.1.232"`), confirming defense-in-depth restriction to `10.0.0.0/8`.
   - **Authorized Internal Segment (`dns` `10.0.1.10` $\rightarrow$ `10.0.2.10:5432`):**
     ```bash
     psql "host=db.corp.test hostaddr=10.0.2.10 port=5432 dbname=corpdb user=news_reader sslmode=verify-full sslrootcert=~/ca.crt" -c "SELECT * FROM news;"
     ```
     - **Expected result:** Connection succeeds over `TLSv1.3` (`verify-full` passes against `db.corp.test`) and returns the rows from `corpdb.news`.

### 3.4 Verify Inter-Segment Isolation & Hidden Primary DNS (`10.0.3.10`)

1. **Public Secondary $\leftrightarrow$ Hidden Primary DNS Synchronization (`dns` `10.0.1.10` $\leftrightarrow$ `trusted` `10.0.3.10:53`):**
   ```bash
   dig @10.0.3.10 corp.test SOA +dnssec
   ```
   - **Expected result:** Run from `10.0.1.10`, returns `status: NOERROR` with authoritative `SOA` and `RRSIG` records.

2. **Block Unauthorized Internal Access to Hidden Primary DNS (`business` `10.0.2.10` $\rightarrow$ `trusted` `10.0.3.10:53`):**
   ```bash
   dig @10.0.3.10 corp.test +time=3 +tries=1
   ```
   - **Expected result:** Fails with `connection timed out; no servers could be reached` (blocked by both Gateway and Trusted `nftables` rules).

3. **Block Unauthorized Lateral Access to Trusted Host (`business` `10.0.2.10` $\rightarrow$ `trusted` `10.0.3.10:22`):**
   ```bash
   nc -zv -w 3 10.0.3.10 22
   ```
   - **Expected result:** Fails with `Connection timed out`, confirming `trusted` only accepts port `8888` from `10.0.2.0/24`.