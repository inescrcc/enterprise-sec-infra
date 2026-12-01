# PostgreSQL Security & TLS 1.3 Setup (`db.corp.test`)

Commands executed on the `business` node (`10.0.2.10`) to install PostgreSQL 18, enforce TLS 1.3 with PKI certificates, configure SCRAM-SHA-256 authentication, and apply RBAC policies.

## 1. Installation & Certificate Deployment

```bash
# Install PostgreSQL server and client
sudo apt update && sudo apt install -y postgresql postgresql-client

# Move certificates from /tmp and set strict ownership/permissions
sudo mkdir -p /etc/postgresql/18/main/certs
sudo mv /tmp/ca.crt /tmp/db.crt /tmp/db.key /etc/postgresql/18/main/certs/

sudo chown -R postgres:postgres /etc/postgresql/18/main/certs
sudo chmod 700 /etc/postgresql/18/main/certs
sudo chmod 600 /etc/postgresql/18/main/certs/db.key
sudo chmod 644 /etc/postgresql/18/main/certs/db.crt /etc/postgresql/18/main/certs/ca.crt
```

## 2. TLS 1.3 & SCRAM-SHA-256 Configuration (postgresql.conf)
```bash
sudo tee -a /etc/postgresql/18/main/postgresql.conf << 'EOF'

# === Security & TLS 1.3 Configuration ===
listen_addresses = '*'
ssl = on
ssl_cert_file = '/etc/postgresql/18/main/certs/db.crt'
ssl_key_file = '/etc/postgresql/18/main/certs/db.key'
ssl_ca_file = '/etc/postgresql/18/main/certs/ca.crt'
ssl_min_protocol_version = 'TLSv1.3'
password_encryption = 'scram-sha-256'
EOF
```

## 3. Host-Based Access Control (pg_hba.conf)
```bash
# Backup original configuration and enforce hostssl + scram-sha-256
sudo cp /etc/postgresql/18/main/pg_hba.conf /etc/postgresql/18/main/pg_hba.conf.bak

sudo tee /etc/postgresql/18/main/pg_hba.conf << 'EOF'
# TYPE  DATABASE        USER            ADDRESS                 METHOD
local   all             postgres                                peer
hostssl all             all             127.0.0.1/32            scram-sha-256
hostssl all             all             10.0.0.0/8              scram-sha-256
EOF

# Enable on boot, restart, and verify service status
sudo systemctl enable postgresql
sudo systemctl restart postgresql
sudo systemctl status postgresql --no-pager
```

## 4. Database, Schema & RBAC Initialization
```bash
sudo -u postgres psql

CREATE DATABASE corpdb;

\c corpdb

CREATE TABLE news (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    title VARCHAR(255) NOT NULL,
    content TEXT NOT NULL,
    author_id INT NOT NULL
);

CREATE ROLE news_writer LOGIN PASSWORD 'WriterPass2026!';
CREATE ROLE news_reader LOGIN PASSWORD 'ReaderPass2026!';

REVOKE ALL ON DATABASE corpdb FROM PUBLIC;
REVOKE ALL ON SCHEMA public FROM PUBLIC;

GRANT CONNECT ON DATABASE corpdb TO news_writer, news_reader;
GRANT USAGE ON SCHEMA public TO news_writer, news_reader;

GRANT SELECT, INSERT ON TABLE news TO news_writer;
GRANT SELECT ON TABLE news TO news_reader;

\q
```

## 5. Verification Tests (TLS 1.3 & RBAC)
```bash
# Copy Root CA certificate for client-side verification
sudo cp /etc/postgresql/18/main/certs/ca.crt /home/kali/ca.crt
sudo chown kali:kali /home/kali/ca.crt

# Test 1: Unencrypted connection (expected: rejected)
psql "host=10.0.2.10 dbname=corpdb user=news_writer sslmode=disable"

# Test 2: TLS 1.3 verify-full as news_writer (expected: SELECT & INSERT succeed)
psql "host=10.0.2.10 dbname=corpdb user=news_writer sslmode=verify-full sslrootcert=/home/kali/ca.crt"

-- Inside psql (news_writer):
INSERT INTO news (title, content, author_id) VALUES ('Teste TLS', 'Ligacao segura ativa', 1);
SELECT * FROM news;
\q

# Test 3: TLS 1.3 verify-full as news_reader (expected: SELECT succeeds, INSERT denied)
psql "host=10.0.2.10 dbname=corpdb user=news_reader sslmode=verify-full sslrootcert=/home/kali/ca.crt"

-- Inside psql (news_reader):
SELECT * FROM news;
INSERT INTO news (title, content, author_id) VALUES ('Teste Bloqueio', 'Deve falhar', 2);
\q
```