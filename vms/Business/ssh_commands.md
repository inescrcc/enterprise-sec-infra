# OpenSSH Server Hardening & SSH CA Configuration (`business.corp.test`)

This guide documents the deployment and hardening of the OpenSSH server on VM `business.corp.test` (`10.0.2.10`), using VM `trusted.corp.test` (`10.0.3.10`) to host the SSH User Certificate Authority (CA), and the **Client Host/VM** to test authenticated sessions, session concurrency limits, and `fail2ban` brute-force blocking.

---

## Step 1 — Create the SSH User CA on `trusted` (`10.0.3.10`)

Run these commands on **`trusted.corp.test`** to generate an Ed25519 SSH CA key pair for signing administrator user keys (keeping the private key strictly inside the Trusted Entity):

```bash
sudo mkdir -p /opt/ssh-ca
sudo chmod 700 /opt/ssh-ca

# Generate the SSH User CA key pair (set a strong passphrase when prompted)
sudo ssh-keygen -t ed25519 -f /opt/ssh-ca/ssh_user_ca -C "CorpTest SSH User CA"
sudo chmod 400 /opt/ssh-ca/ssh_user_ca
sudo chmod 644 /opt/ssh-ca/ssh_user_ca.pub
```

Copy the **public** CA key (`ssh_user_ca.pub`) to the **`business`** VM (`10.0.2.10`):

```bash
scp /opt/ssh-ca/ssh_user_ca.pub kali@10.0.2.10:/tmp/
```

---

## Step 2 — Generate and Sign the Administrator SSH Key (Kali Linux)

1. **On the `client` VM (`client.corp.test`)**, generate an administrator Ed25519 key pair and display the public key:
   ```bash
   mkdir -p ~/.ssh && chmod 700 ~/.ssh
   ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519_corp -C "admin@corp.test"
   cat ~/.ssh/id_ed25519_corp.pub
   ```

2. **On the `trusted` VM (`trusted.corp.test` — `10.0.3.10`)**, paste the client's public key into `/tmp/id_ed25519_corp.pub`, sign it with the SSH CA (30-day validity for principal `kali`), and print the resulting certificate:
   ```bash
   cat << 'EOF' > /tmp/id_ed25519_corp.pub
   <PASTE_CLIENT_PUBLIC_KEY_HERE>
   EOF

   sudo ssh-keygen -s /opt/ssh-ca/ssh_user_ca \
     -I "admin-kali-cert" \
     -n kali \
     -V +30d \
     /tmp/id_ed25519_corp.pub

   cat /tmp/id_ed25519_corp-cert.pub
   ```

3. **Back on the `client` VM (`client.corp.test`)**, save the signed certificate into `~/.ssh/` alongside the key pair and inspect its fields:
   ```bash
   cat << 'EOF' > ~/.ssh/id_ed25519_corp-cert.pub
   <PASTE_SIGNED_CERTIFICATE_HERE>
   EOF

   chmod 644 ~/.ssh/id_ed25519_corp-cert.pub
   ssh-keygen -L -f ~/.ssh/id_ed25519_corp-cert.pub
   ```

4. **On the `trusted` VM (`trusted.corp.test`)**, remove the temporary files from `/tmp/`:
   ```bash
   sudo rm -f /tmp/id_ed25519_corp.pub /tmp/id_ed25519_corp-cert.pub
   ```

## Step 3 — Harden OpenSSH Server on `business` (`10.0.2.10`)

Run the following commands on **`business.corp.test`** (`10.0.2.10`):

```bash
# 0. Install OpenSSH server, fail2ban, and systemd journal backend
sudo apt update && sudo apt install -y openssh-server fail2ban python3-systemd

# 1. Install the SSH CA public key
sudo mkdir -p /etc/ssh/ca
sudo mv /tmp/ssh_user_ca.pub /etc/ssh/ca/ssh_user_ca.pub
sudo chown -R root:root /etc/ssh/ca
sudo chmod 755 /etc/ssh/ca
sudo chmod 644 /etc/ssh/ca/ssh_user_ca.pub

# 2. Backup the original sshd_config
sudo cp /etc/ssh/sshd_config /etc/ssh/sshd_config.bak

# 3. Apply hardened configuration
cat << 'EOF' | sudo tee /etc/ssh/sshd_config
# Network & Protocol
Port 22
AddressFamily inet
ListenAddress 0.0.0.0
Protocol 2

# Host Keys
HostKey /etc/ssh/ssh_host_ed25519_key
HostKey /etc/ssh/ssh_host_ecdsa_key

# Post-Quantum Hybrid Key Exchange & Strong Ciphers
KexAlgorithms mlkem768x25519-sha256,curve25519-sha256,curve25519-sha256@libssh.org
Ciphers chacha20-poly1305@openssh.com,aes256-gcm@openssh.com
MACs hmac-sha2-512-etm@openssh.com,hmac-sha2-256-etm@openssh.com

# Authentication (Certificate-Based Only, No Passwords, No Root)
PermitRootLogin no
PubkeyAuthentication yes
TrustedUserCAKeys /etc/ssh/ca/ssh_user_ca.pub
PasswordAuthentication no
PermitEmptyPasswords no
KbdInteractiveAuthentication no
ChallengeResponseAuthentication no
UsePAM yes

# Access Control & Concurrency / Session Limits
AllowUsers kali
MaxAuthTries 3
LoginGraceTime 30
MaxSessions 2
MaxStartups 3:50:5

# Session Hardening & Logging
X11Forwarding no
AllowTcpForwarding no
AllowAgentForwarding no
PermitTunnel no
ClientAliveInterval 300
ClientAliveCountMax 2
SyslogFacility AUTH
LogLevel VERBOSE

Subsystem sftp /usr/lib/openssh/sftp-server
EOF

# 4. Validate syntax and restart OpenSSH
sudo sshd -t && sudo systemctl enable --now ssh && sudo systemctl restart ssh
```

---

## Step 4 — Configure Brute-Force Protection (`fail2ban`) on `business` (`10.0.2.10`)

Install and configure `fail2ban` on **`business.corp.test`** to ban any IP after 3 failed authentication attempts within 10 minutes:

```bash
sudo apt update && sudo apt install -y fail2ban

cat << 'EOF' | sudo tee /etc/fail2ban/jail.local
[DEFAULT]
bantime  = 10m
findtime = 10m
maxretry = 3
backend  = systemd

[sshd]
enabled  = true
port     = ssh
filter   = sshd
maxretry = 3
bantime  = 15m
EOF

sudo systemctl enable --now fail2ban
sudo systemctl restart fail2ban
sudo fail2ban-client status sshd
```

---

## Step 5 — Functional Verification Tests (for Report Section 5)

Run these tests from your **Client machine** against `10.0.2.10` (or `192.168.1.75` while testing from Windows):

1. **Test 1 — Reject Password / Unsigned Key Login (`T-SSH-01a`):**
   ```powershell
   ssh -o PubkeyAuthentication=no kali@10.0.2.10
   ```
   **Expected:** `Permission denied (publickey).`

2. **Test 2 — Certificate Login & PQC Key Exchange Verification (`T-SSH-01b`):**
   ```powershell
   ssh -vv -i $HOME\.ssh\id_ed25519_corp kali@10.0.2.10
   ```
   **Expected:** Login succeeds without a password prompt; verbose output confirms `Server accepts key: ... ED25519-CERT` and `kex: algorithm: mlkem768x25519-sha256`.

3. **Test 3 — Session Limit Enforcement (`T-SSH-01c`):**
   Open 5 concurrent unauthenticated TCP connections to saturate `MaxStartups 3:50:5` and attempt a 6th SSH connection from `client`:
   ```bash
   for i in 1 2 3 4 5; do (sleep 10 | nc 10.0.2.10 22 >/dev/null) & done
   sleep 1
   ssh -o ConnectTimeout=3 -i ~/.ssh/id_ed25519_corp kali@10.0.2.10

4. **Test 4 — `fail2ban` Brute-Force Ban (`T-SSH-01d`):**
   From a secondary test IP (e.g., `dns` VM `10.0.1.10`), attempt 3 failed SSH logins (`ssh -i /dev/null kali@10.0.2.10`):
   ```bash
   for i in 1 2 3; do ssh -o StrictHostKeyChecking=accept-new -o IdentitiesOnly=yes -i /dev/null kali@10.0.2.10; done
   ```
   Then check on `business`:

   ```bash
   sudo fail2ban-client status sshd
   ```
   **Expected:** `Currently banned: 1` listing the attacker's IP, and subsequent connection attempts from that IP are rejected (`Connection refused`).

---

## Step 6 — Export Clean Configuration Files for Git (`Business/` folder)

Copy the non-sensitive configuration files to `~/Desktop/CC/` on `business` to commit to `vms/Business/`:

```bash
cp /etc/ssh/sshd_config ~/Desktop/CC/
cp /etc/fail2ban/jail.local ~/Desktop/CC/
cp /etc/ssh/ca/ssh_user_ca.pub ~/Desktop/CC/
```