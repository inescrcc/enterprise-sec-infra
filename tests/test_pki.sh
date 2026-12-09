#!/bin/bash
echo "=================================================="
echo "   PKI SECURITY & RESILIENCE TEST (trusted)       "
echo "=================================================="

PKI_DIR="/opt/pki"
OCSP_URL="http://127.0.0.1:8888"

# 1. Unauthorized Private Key Access Test
echo -e "\n[1] Testing unauthorized read access to CA private keys..."
if cat "$PKI_DIR/private/ca.key" >/dev/null 2>&1; then
    echo "    [FAIL] Unprivileged user read ca.key!"
else
    echo "    [PASS] Access denied to $PKI_DIR/private/ca.key (Permission denied)"
fi

# 2. Valid Certificate OCSP Check
echo -e "\n[2] Testing OCSP status for valid certificate (ocsp.crt)..."
OUT_GOOD=$(openssl ocsp -CAfile "$PKI_DIR/certs/ca.crt" \
    -url "$OCSP_URL" \
    -issuer "$PKI_DIR/certs/ca.crt" \
    -cert "$PKI_DIR/certs/ocsp.crt" 2>&1)

if echo "$OUT_GOOD" | grep -q "ocsp.crt: good"; then
    echo "    [PASS] OCSP responder verified certificate status: GOOD"
else
    echo "    [FAIL] Unexpected OCSP output: $OUT_GOOD"
fi

# 3. Revoked Certificate Replay & CRL Verification
echo -e "\n[3] Testing revoked certificate detection (OCSP + CRL)..."
REVOKED_SERIAL=$(awk '$1=="R" {print $4; exit}' "$PKI_DIR/index.txt")
if [ -n "$REVOKED_SERIAL" ]; then
    OUT_REV=$(openssl ocsp -CAfile "$PKI_DIR/certs/ca.crt" \
        -url "$OCSP_URL" \
        -issuer "$PKI_DIR/certs/ca.crt" \
        -serial "0x$REVOKED_SERIAL" 2>&1)
    if echo "$OUT_REV" | grep -q "revoked"; then
        echo "    [PASS] OCSP flagged serial 0x$REVOKED_SERIAL as: REVOKED"
    else
        echo "    [FAIL] OCSP did not report revoked status."
    fi

    if openssl crl -in "$PKI_DIR/crl/ca.crl" -noout -text | grep -qi "${REVOKED_SERIAL#0}"; then
        echo "    [PASS] Serial $REVOKED_SERIAL confirmed present in CRL (ca.crl)"
    else
        echo "    [FAIL] Serial missing from CRL."
    fi
else
    echo "    [INFO] No revoked serial found in index.txt"
fi

# 4. Rogue / Self-Signed Certificate Forgery Test
echo -e "\n[4] Testing rejection of forged self-signed certificate..."
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-384 \
    -keyout /tmp/rogue.key -out /tmp/rogue.crt -days 1 -nodes \
    -subj "/CN=rogue.corp.test" >/dev/null 2>&1

if openssl verify -CAfile "$PKI_DIR/certs/ca.crt" /tmp/rogue.crt >/dev/null 2>&1; then
    echo "    [FAIL] Rogue certificate was accepted!"
else
    echo "    [PASS] Forged certificate rejected by Root CA trust store"
fi
rm -f /tmp/rogue.key /tmp/rogue.crt

echo -e "\n=================================================="
echo "   PKI RESILIENCE TEST COMPLETED                  "
echo "=================================================="
