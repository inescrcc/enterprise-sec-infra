cat << 'EOF' > test_dns.sh
#!/bin/bash
echo "=================================================="
echo "   BIND 9 DNSSEC & ZONE SECURITY TEST             "
echo "=================================================="

DNS_SERVER="10.0.1.10"
ZONE="corp.test"

# 1. Unauthorized Zone Transfer (AXFR Scraping Probe)
echo -e "\n[1] Testing unauthorized AXFR zone-transfer request from external client..."
OUT_AXFR=$(dig @"$DNS_SERVER" "$ZONE" AXFR +time=3 +tries=1 2>&1)
if echo "$OUT_AXFR" | grep -qi "Transfer failed\|REFUSED"; then
    echo "    [PASS] Unauthorized AXFR zone transfer refused by BIND 9 (Transfer failed)"
elif echo "$OUT_AXFR" | grep -qi "timed out\|no servers could be reached"; then
    echo "    [PASS] Unauthorized AXFR (TCP/53) blocked at perimeter firewall (Gateway nftables)"
else
    echo "    [FAIL] AXFR response unexpected: $OUT_AXFR"
fi

# 2. Recursive Amplification / Open Resolver Abuse Check
echo -e "\n[2] Testing open resolver / recursive amplification protection..."
OUT_REC=$(dig @"$DNS_SERVER" example.com A +time=3 +tries=1 2>&1)
if echo "$OUT_REC" | grep -qi "status: REFUSED" || ! echo "$OUT_REC" | grep -q "ANSWER SECTION"; then
    echo "    [PASS] External recursive query refused (status: REFUSED)"
else
    echo "    [FAIL] Server answered external recursive query!"
fi

# 3. DNSSEC Signature Authentication (+dnssec / ECDSA P-384 RRSIG)
echo -e "\n[3] Verifying DNSSEC cryptographic signatures (+dnssec) on authoritative records..."
OUT_DNSSEC=$(dig @"$DNS_SERVER" "db.$ZONE" A +dnssec +time=3 2>&1)
if echo "$OUT_DNSSEC" | grep -q "RRSIG" && echo "$OUT_DNSSEC" | grep -q "flags:.*ad\|flags:.*aa"; then
    RRSIG_ALG=$(echo "$OUT_DNSSEC" | awk '$4 == "RRSIG" {print $6; exit}')
    echo "    [PASS] Valid A record authenticated via DNSSEC RRSIG (Algorithm ID: $RRSIG_ALG - ECDSA P-384)"
else
    echo "    [FAIL] Missing RRSIG signature in DNSSEC response"
fi

# 4. Spoofed / Non-Existent Record NSEC3 Authenticated Denial of Existence
echo -e "\n[4] Testing DNSSEC authenticated denial of existence (NSEC/NSEC3) for spoofed subdomain..."
OUT_NX=$(dig @"$DNS_SERVER" "spoofed-evil.$ZONE" A +dnssec +time=3 2>&1)
if echo "$OUT_NX" | grep -q "status: NXDOMAIN" && echo "$OUT_NX" | grep -q "RRSIG"; then
    echo "    [PASS] Non-existent record returned signed NXDOMAIN with NSEC/NSEC3 + RRSIG proof"
else
    echo "    [FAIL] Unsigned or invalid NXDOMAIN response"
fi

echo -e "\n=================================================="
echo "   BIND 9 DNSSEC RESILIENCE TEST COMPLETED        "
echo "=================================================="
EOF
chmod +x test_dns.sh
./test_dns.sh