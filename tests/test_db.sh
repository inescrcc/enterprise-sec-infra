cat << 'EOF' > test_db.sh
#!/bin/bash
echo "=================================================="
echo "   POSTGRESQL SECURITY & RESILIENCE TEST          "
echo "=================================================="

DB_HOST="10.0.2.10"
DB_NAME="corpdb"
DB_USER="news_reader"
CA_CERT="/home/kali/ca.crt"

# Fallback path if ca.crt is in PostgreSQL certs directory
if [ ! -f "$CA_CERT" ]; then
    CA_CERT="/etc/postgresql/18/main/certs/ca.crt"
fi

read -rsp "Enter password for PostgreSQL role '$DB_USER': " PGPASS
echo ""
export PGPASSWORD="$PGPASS"

# 1. Unencrypted Connection Downgrade Test
echo -e "\n[1] Testing rejection of unencrypted connection (sslmode=disable)..."
OUT_PLAIN=$(psql "host=$DB_HOST dbname=$DB_NAME user=$DB_USER sslmode=disable" -c "SELECT 1;" 2>&1)
if echo "$OUT_PLAIN" | grep -qi "no pg_hba.conf entry\|encryption"; then
    echo "    [PASS] Unencrypted session blocked by pg_hba.conf"
else
    echo "    [FAIL] Unexpected response: $OUT_PLAIN"
fi

# 2. Authorized TLS 1.3 Connection & Read Access
echo -e "\n[2] Testing authorized TLS 1.3 read query as '$DB_USER'..."
OUT_SELECT=$(psql "host=db.corp.test hostaddr=$DB_HOST dbname=$DB_NAME user=$DB_USER sslmode=verify-full sslrootcert=$CA_CERT" \
    -t -A -c "SELECT count(*) FROM news;" 2>&1)
if [[ "$OUT_SELECT" =~ ^[0-9]+$ ]]; then
    echo "    [PASS] TLS 1.3 verify-full connected; SELECT returned $OUT_SELECT row(s)"
else
    echo "    [FAIL] Could not query news table: $OUT_SELECT"
fi

# 3. Stacked SQL Injection Payload (DROP TABLE)
echo -e "\n[3] Testing stacked SQL injection payload (SELECT ...; DROP TABLE news;--)..."
OUT_SQLI=$(psql "host=db.corp.test hostaddr=$DB_HOST dbname=$DB_NAME user=$DB_USER sslmode=verify-full sslrootcert=$CA_CERT" \
    -c "SELECT * FROM news WHERE id IS NOT NULL; DROP TABLE news;--" 2>&1)
if echo "$OUT_SQLI" | grep -qi "permission denied\|must be owner"; then
    echo "    [PASS] Stacked DDL payload blocked: $(echo "$OUT_SQLI" | grep -i "ERROR:" | head -n 1)"
else
    echo "    [FAIL] Stacked SQLi was not blocked properly: $OUT_SQLI"
fi

# 4. Unauthorized Write / Privilege Escalation (INSERT / UPDATE / DELETE)
echo -e "\n[4] Testing unauthorized write escalation (INSERT / UPDATE / DELETE)..."
OUT_INS=$(psql "host=db.corp.test hostaddr=$DB_HOST dbname=$DB_NAME user=$DB_USER sslmode=verify-full sslrootcert=$CA_CERT" \
    -c "INSERT INTO news (title, content) VALUES ('hacked', 'sqli');" 2>&1)
OUT_UPD=$(psql "host=db.corp.test hostaddr=$DB_HOST dbname=$DB_NAME user=$DB_USER sslmode=verify-full sslrootcert=$CA_CERT" \
    -c "UPDATE news SET title='hacked';" 2>&1)
OUT_DEL=$(psql "host=db.corp.test hostaddr=$DB_HOST dbname=$DB_NAME user=$DB_USER sslmode=verify-full sslrootcert=$CA_CERT" \
    -c "DELETE FROM news;" 2>&1)

if echo "$OUT_INS" | grep -qi "permission denied" && \
   echo "$OUT_UPD" | grep -qi "permission denied" && \
   echo "$OUT_DEL" | grep -qi "permission denied"; then
    echo "    [PASS] INSERT, UPDATE, and DELETE all rejected (ERROR: permission denied for table news)"
else
    echo "    [FAIL] One or more write statements succeeded!"
fi

unset PGPASSWORD
echo -e "\n=================================================="
echo "   POSTGRESQL RESILIENCE TEST COMPLETED           "
echo "=================================================="
EOF