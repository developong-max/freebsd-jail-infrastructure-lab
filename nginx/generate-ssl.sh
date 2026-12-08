#!/bin/sh
# Generate self-signed SSL certificate for InfraTester Lab

SSL_DIR="/usr/local/etc/nginx/ssl"
mkdir -p "$SSL_DIR"

cd "$SSL_DIR"

openssl req -x509 -nodes -days 365 -newkey rsa:2048     -keyout infra-lab.key     -out infra-lab.crt     -subj "/C=GH/ST=Accra/L=Accra/O=DevSecOps Lab/CN=localhost"     -addext "subjectAltName=DNS:localhost,IP:192.168.56.10,IP:127.0.0.1"

chmod 600 infra-lab.key
chmod 644 infra-lab.crt

echo "SSL certificates generated in $SSL_DIR"
echo "Certificate: infra-lab.crt"
echo "Private Key: infra-lab.key"
