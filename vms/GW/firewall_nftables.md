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

