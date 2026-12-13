# PKI Setup & Lifecycle Commands (`trusted.corp.test`)

Commands executed on the `trusted` node (`10.0.3.10`) to initialize the Root CA (ECDSA P-384 / SHA-384), issue service certificates, and validate revocation via OCSP and CRL.

## 1. Dedicated User & Directory Structure

```bash
sudo useradd -m -s /bin/bash pkiadmin
sudo mkdir -p /opt/pki/{certs,crl,newcerts,private}
sudo touch /opt/pki/index.txt
echo 1000 | sudo tee /opt/pki/serial
echo 1000 | sudo tee /opt/pki/crlnumber

sudo chown -R pkiadmin:pkiadmin /opt/pki
sudo chmod 700 /opt/pki/private

sudo su - pkiadmin
cd /opt/pki
```

## 2. Root CA Generation (ECDSA P-384 + AES-256)
```bash
# Generate encrypted Root CA private key
openssl ecparam -name secp384r1 -genkey | openssl pkey -aes256 -out private/ca.key
chmod 400 private/ca.key

# Generate self-signed Root CA certificate (10 years)
openssl req -config openssl.cnf \
  -key private/ca.key \
  -new -x509 -days 3650 -sha384 -extensions v3_ca \
  -subj "/C=PT/O=CorpTest/CN=CorpTest Root CA" \
  -out certs/ca.crt
chmod 444 certs/ca.crt
```
## 3. Database Server Certificate (db.corp.test)
```Bash
# Generate server private key
openssl ecparam -name secp384r1 -genkey -noout -out private/db.key
chmod 400 private/db.key

# Generate CSR with SAN (DNS + IP)
openssl req -config openssl.cnf \
  -key private/db.key \
  -new -sha384 \
  -subj "/C=PT/O=CorpTest/CN=db.corp.test" \
  -addext "subjectAltName=DNS:db.corp.test,IP:10.0.2.10" \
  -out certs/db.csr

# Sign certificate with Root CA
openssl ca -config openssl.cnf \
    -extensions server_cert \
    -days 365 -notext -md sha384 \
    -in certs/db.csr \
    -out certs/db.crt
```

## 4. OCSP Responder Setup & Verification
```Bash
# Generate OCSP signing key and CSR
openssl ecparam -name secp384r1 -genkey -noout -out private/ocsp.key
chmod 400 private/ocsp.key
openssl req -config openssl.cnf \
  -key private/ocsp.key \
  -new -sha384 \
  -subj "/C=PT/O=CorpTest/CN=ocsp.corp.test" \
  -out certs/ocsp.csr

# Sign OCSP certificate
openssl ca -config openssl.cnf -extensions ocsp \
  -days 365 -notext -md sha384 \
  -in certs/ocsp.csr \
  -out certs/ocsp.crt

# Start OCSP responder on port 8888
openssl ocsp -port 8888 -text \
  -index index.txt \
  -CA certs/ca.crt \
  -rkey private/ocsp.key \
  -rsigner certs/ocsp.crt &

# Query status of database certificate (expected: good)
openssl ocsp -CAfile certs/ca.crt \
  -url http://10.0.3.10:8888 \
  -issuer certs/ca.crt \
  -cert certs/db.crt
```
## 5. Certificate Revocation & CRL Generation
```Bash
# Issue a disposable test certificate
openssl ecparam -name secp384r1 -genkey -noout -out private/test.key
openssl req -config openssl.cnf \
    -key private/test.key -new -sha384 \
    -subj "/C=PT/O=CorpTest/CN=test.corp.test" \
    -out certs/test.csr
openssl ca -config openssl.cnf \
    -extensions server_cert \
    -days 30 -notext -md sha384 \
    -in certs/test.csr \
    -out certs/test.crt

# Revoke test certificate and generate CRL
openssl ca -config openssl.cnf -revoke certs/test.crt
openssl ca -config openssl.cnf -gencrl -out crl/ca.crl

# Restart OCSP responder to reload index.txt
pkill -f "openssl ocsp"
openssl ocsp -port 8888 -index index.txt -CA certs/ca.crt -rkey private/ocsp.key -rsigner certs/ocsp.crt &

# Verify revocation via index.txt, OCSP (expected: revoked), and CRL
cat index.txt
openssl ocsp -CAfile certs/ca.crt -url http://10.0.3.10:8888 -issuer certs/ca.crt -cert certs/test.crt
openssl crl -in crl/ca.crl -noout -text
```