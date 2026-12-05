# DNS & DNSSEC Deployment Guide (BIND 9 — Hidden Primary / Public Secondary)

## Architecture & Repository Structure
- **Hidden Primary (`trusted.corp.test` — `10.0.3.10`):** Holds the authoritative zone file `db.corp.test`, signs records using **ECDSA P-384 (Algorithm 14 / `ECDSAP384SHA384`)**, and allows `AXFR`/`IXFR` zone transfers exclusively to `10.0.1.10` authenticated via **TSIG (`hmac-sha256`)**.
- **Public Secondary (`dns.corp.test` — `10.0.1.10`):** Serves authoritative DNS queries (`UDP/TCP 53`) with `recursion no;`, pulls signed zone updates from `10.0.3.10` via TSIG, and never stores DNSSEC private signing keys.

### Git Repository Layout
- `trusted/dns/`: `named.conf.options`, `named.conf.local`, `db.corp.test`, `dsset-corp.test.`
- `dmz/dns/`: `dns_commands.md`, `named.conf.options`, `named.conf.local`
- **Excluded from Git:** `*.private` (KSK/ZSK private signing keys) and `tsig.key` (HMAC-SHA256 shared secret).

---

## Step 1: Install BIND 9 on Both VMs (`trusted` & `dmz`)

Run on **both** `trusted.corp.test` (`10.0.3.10`) and `dns.corp.test` (`10.0.1.10`):

```bash
sudo apt update && sudo apt install -y bind9 bind9-utils dnsutils
```

---

## Step 2: Generate TSIG Key on Hidden Primary (`10.0.3.10`)

Run on `trusted.corp.test` (`10.0.3.10`):

```bash
sudo tsig-keygen -a hmac-sha256 tsig-corp-transfer | sudo tee /etc/bind/tsig.key
sudo chown root:bind /etc/bind/tsig.key
sudo chmod 640 /etc/bind/tsig.key
sudo cat /etc/bind/tsig.key
```

Copy the exact `key "tsig-corp-transfer" { ... };` block into `/etc/bind/tsig.key` on the Public Secondary (`10.0.1.10`) and apply the same permissions:
```bash
sudo chown root:bind /etc/bind/tsig.key
sudo chmod 640 /etc/bind/tsig.key
```

---

## Step 3: Configure Hidden Primary (`trusted.corp.test` — `10.0.3.10`)

### 3.1 Configure `/etc/bind/named.conf.options`

```bash
sudo tee /etc/bind/named.conf.options << 'EOF'
options {
    directory "/var/cache/bind";
    listen-on { 127.0.0.1; 10.0.3.10; };
    listen-on-v6 { none; };

    recursion no;
    allow-recursion { none; };
    allow-query { 10.0.1.10; 127.0.0.1; };
    allow-transfer { none; };

    dnssec-validation auto;
    version "not disclosed";
};
EOF

# Verify with 
sudo named-checkconf /etc/bind/named.conf.options 
```

### 3.2 Create Authoritative Zone `/etc/bind/zones/db.corp.test`


Create `/etc/bind/zones/db.corp.test`:

```bash
sudo mkdir -p /etc/bind/zones
sudo tee /etc/bind/zones/db.corp.test << 'EOF'
$TTL 3600
@   IN  SOA trusted.corp.test. admin.corp.test. (
            2026120401  ; Serial (YYYYMMDDNN)
            3600        ; Refresh
            900         ; Retry
            604800      ; Expire
            300 )       ; Negative Cache TTL

@           IN  NS      dns.corp.test.
gw          IN  A       10.0.1.1
dns         IN  A       10.0.1.10
business    IN  A       10.0.2.10
db          IN  A       10.0.2.10
trusted     IN  A       10.0.3.10
EOF

# Verify with 
sudo named-checkzone corp.test /etc/bind/zones/db.corp.test
```

### 3.3 Generate DNSSEC Keys (ECDSA P-384 / Algorithm 14) & Sign Zone

```bash
cd /etc/bind/zones

# Generate Key Signing Key (KSK) - ECDSAP384SHA384
sudo dnssec-keygen -a ECDSAP384SHA384 -f KSK -n ZONE corp.test

# Generate Zone Signing Key (ZSK) - ECDSAP384SHA384
sudo dnssec-keygen -a ECDSAP384SHA384 -n ZONE corp.test

# Include public keys in the zone file before signing
sudo tee -a /etc/bind/zones/db.corp.test << 'EOF'
$INCLUDE /etc/bind/zones/Kcorp.test.+014+41856.key$INCLUDE /etc/bind/zones/Kcorp.test.+014+62832.key
EOF

# Sign the zone with NSEC3 (generates db.corp.test.signed and dsset-corp.test.)
sudo dnssec-signzone -S -3 $(openssl rand -hex 16) -N INCREMENT -o corp.test -t db.corp.test

# Harden directory and key permissions
sudo chown -R root:bind /etc/bind/zones
sudo chmod 750 /etc/bind/zones
sudo sh -c 'chmod 640 /etc/bind/zones/*.private && chmod 644 /etc/bind/zones/*.key /etc/bind/zones/db.corp.test* /etc/bind/zones/dsset-corp.test.'

# Verify with
sudo named-checkzone -i full corp.test /etc/bind/zones/db.corp.test.signed
```

### 3.4 Configure `/etc/bind/named.conf.local`

```bash
sudo tee /etc/bind/named.conf.local << 'EOF'
include "/etc/bind/tsig.key";

zone "corp.test" {
    type primary;
    file "/etc/bind/zones/db.corp.test.signed";
    allow-transfer { key "tsig-corp-transfer"; };
    also-notify { 10.0.1.10 key "tsig-corp-transfer"; };
};
EOF
```

### 3.5 Validate & Start BIND 9 on `10.0.3.10`

```bash
sudo named-checkconf
sudo named-checkzone corp.test /etc/bind/zones/db.corp.test.signed
sudo systemctl enable --now named
sudo systemctl restart named
sudo systemctl status named
```

---

## Step 4: Configure Public Secondary (`dns.corp.test` — `10.0.1.10`)

### 4.1 Configure `/etc/bind/named.conf.options`

```bash
sudo tee /etc/bind/named.conf.options << 'EOF'
options {
    directory "/var/cache/bind";
    listen-on { 127.0.0.1; 10.0.1.10; };
    listen-on-v6 { none; };

    recursion no;
    allow-recursion { none; };
    allow-query { any; };
    allow-transfer { none; };

    dnssec-validation auto;
    version "not disclosed";
};
EOF
```

### 4.2 Configure `/etc/bind/named.conf.local`

```bash
sudo tee /etc/bind/named.conf.local << 'EOF'
include "/etc/bind/tsig.key";

zone "corp.test" {
    type secondary;
    file "/var/cache/bind/db.corp.test.signed";
    primaries { 10.0.3.10 key "tsig-corp-transfer"; };
    allow-notify { 10.0.3.10; };
    allow-transfer { none; };
};
EOF
```

### 4.3 Validate & Start BIND 9 on `10.0.1.10`

```bash
sudo named-checkconf
sudo systemctl enable --now named
sudo systemctl restart named
sudo systemctl status named
sudo ls -la /var/cache/bind/
```

---

## Step 5: Validation Tests (Evidence for `T-DNS-01` & `T-DNS-02`)

### 5.1 Verify TSIG Zone Transfer (`AXFR`) on Public Secondary (`10.0.1.10`)

```bash
sudo journalctl -u named -n 30 | grep -i "transfer of 'corp.test/IN'"
ls -la /var/cache/bind/db.corp.test.signed
```
- **Expected result:** The signed zone file /var/cache/bind/db.corp.test.signed exists and is owned by bind:bind (-rw-r--r-- 1 bind bind 4081), confirming successful TSIG zone transfer from 10.0.3.10.
  
### 5.2 Query DNSSEC Records (`DNSKEY` & `RRSIG`) from External Client (`VM 5`)

```bash
dig @10.0.1.10 corp.test A +dnssec
dig @10.0.1.10 trusted.corp.test A +dnssec
dig @10.0.1.10 corp.test DNSKEY +dnssec
```

- **Expected result:** status: NOERROR with aa flag set and WARNING: recursion requested but not available; corp.test returns SOA and NSEC3 records with RRSIG in the AUTHORITY SECTION; trusted.corp.test resolves to 10.0.3.10 with RRSIG; and DNSKEY returns both ZSK (256) and KSK (257) signed with algorithm 14 (ECDSAP384SHA384).   

### 5.3 Negative Test — Unauthorized Zone Transfer (`AXFR` without TSIG) from External Client (`VM 5`)

```bash
dig @10.0.1.10 corp.test AXFR
dig @10.0.3.10 corp.test AXFR
```

- **Expected result:** Transfer failed. on 10.0.1.10, and Connection to 10.0.3.10#53(10.0.3.10) for corp.test failed: timed out. / no servers could be reached on 10.0.3.10.

### 5.4 Negative Test — Recursion / Open Resolver Blocked (`VM 5`)

```bash
dig @10.0.1.10 google.com A
```

- **Expected result:** status: REFUSED with no ra flag (flags: qr rd), WARNING: recursion requested but not available, and EDE: 20 (Not Authoritative): (recursion disabled), confirming authoritative-only hardening (recursion no;).

