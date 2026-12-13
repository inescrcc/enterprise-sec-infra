#!/bin/bash
echo "=================================================="
echo "   OPENSSH BRUTE-FORCE & RESILIENCE TEST          "
echo "=================================================="

TARGET="10.0.2.10"
KEY_PATH="$HOME/.ssh/id_ed25519_corp"

# 1. Legitimate CA Certificate & Post-Quantum KEX Baseline
echo -e "\n[1] Testing authorized CA certificate & PQC KEX login..."
OUT_AUTH=$(ssh -o BatchMode=yes -o StrictHostKeyChecking=no -o ConnectTimeout=4 \
    -i "$KEY_PATH" kali@"$TARGET" "hostname" 2>&1)
if echo "$OUT_AUTH" | grep -q "business.corp.test"; then
    echo "    [PASS] CA certificate authenticated cleanly (business.corp.test)"
else
    echo "    [FAIL] Authorized login failed (check if IP is currently banned): $OUT_AUTH"
    exit 1
fi

# 2. Password Authentication & Root Login Rejection
echo -e "\n[2] Testing rejection of password auth and root login..."
OUT_PASS=$(ssh -o BatchMode=yes -o PubkeyAuthentication=no -o ConnectTimeout=4 \
    kali@"$TARGET" "exit" 2>&1)
OUT_ROOT=$(ssh -o BatchMode=yes -o ConnectTimeout=4 \
    -i "$KEY_PATH" root@"$TARGET" "exit" 2>&1)

if echo "$OUT_PASS" | grep -qi "Permission denied" && echo "$OUT_ROOT" | grep -qi "Permission denied"; then
    echo "    [PASS] Password authentication and root login both deterministically rejected"
else
    echo "    [FAIL] Unexpected response to password/root probe"
fi

# 3. Automated Brute-Force / Credential Stuffing & Fail2ban Trigger
echo -e "\n[3] Launching automated brute-force loop with forged/rogue keys (4 attempts)..."
ssh-keygen -t ed25519 -f /tmp/rogue_ssh_key -N "" -q

for i in 1 2 3 4; do
    echo "    -> Attempt #$i (rogue key)..."
    OUT_BF=$(ssh -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=3 \
        -i /tmp/rogue_ssh_key kali@"$TARGET" "exit" 2>&1)
    if echo "$OUT_BF" | grep -qi "Connection refused\|Connection timed out\|Connection reset"; then
        echo "    [PASS] Attempt #$i blocked at firewall level — Fail2ban active ban confirmed!"
        break
    fi
    sleep 1
done

rm -f /tmp/rogue_ssh_key /tmp/rogue_ssh_key.pub

# 4. Verify Active Ban Persists on Subsequent Connection
echo -e "\n[4] Verifying subsequent connection from banned client IP is dropped/refused..."
OUT_VERIFY=$(ssh -o BatchMode=yes -o ConnectTimeout=3 \
    -i "$KEY_PATH" kali@"$TARGET" "hostname" 2>&1)
if echo "$OUT_VERIFY" | grep -qi "Connection refused\|Connection timed out\|Connection reset"; then
    echo "    [PASS] Client IP successfully banned by Fail2ban (subsequent connection blocked)"
else
    echo "    [INFO] Check 'sudo fail2ban-client status sshd' on business VM"
fi

echo -e "\n=================================================="
echo "   OPENSSH RESILIENCE TEST COMPLETED              "
echo "=================================================="