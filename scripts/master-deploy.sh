#!/bin/sh
# ============================================================
# InfraTester Lab — Master Deployment Script
# FreeBSD + Jails (5 Jails)
# Includes PostgreSQL Primary + Secondary Streaming Replication
# ============================================================

set -e

# Run as: sh scripts/master-deploy.sh 2>&1 | tee -a /var/log/infra-lab-deploy.log
LOG_FILE="/var/log/infra-lab-deploy.log"

# Passwords are read from lab.env, which is never committed to Git.
LAB_ENV="$(cd "$(dirname "$0")/.." && pwd)/lab.env"
if [ ! -f "$LAB_ENV" ]; then
    echo "lab.env not found. Copy lab.env.example to lab.env and set the passwords."
    exit 1
fi
. "$LAB_ENV"
: "${INFRA_DB_PASSWORD:?Set INFRA_DB_PASSWORD in lab.env}"
: "${REPLICATOR_PASSWORD:?Set REPLICATOR_PASSWORD in lab.env}"
: "${DJANGO_ADMIN_PASSWORD:?Set DJANGO_ADMIN_PASSWORD in lab.env}"
case "$INFRA_DB_PASSWORD$REPLICATOR_PASSWORD$DJANGO_ADMIN_PASSWORD" in
    *change-me*) echo "Replace every change-me value in lab.env first."; exit 1 ;;
esac

# One random Django secret key, shared by both application nodes.
DJANGO_SECRET_KEY="$(openssl rand -hex 32)"

echo "=========================================="
echo "  InfraTester Lab Deployment"
echo "  $(date)"
echo "  5 Jails: nginx, app1, app2, pgprimary, pgsecondary"
echo "=========================================="

# Phase 1: System Preparation
echo ""
echo "[PHASE 1] System Preparation"
echo "=========================================="

freebsd-update fetch install
pkg update && pkg upgrade -y

pkg install -y \
    python311 \
    py311-pip \
    py311-virtualenv \
    py311-psycopg2 \
    py311-gunicorn \
    nginx \
    postgresql17-server \
    postgresql17-client \
    git \
    curl \
    sudo \
    bash \
    vim \
    ca_root_nss \
    openssl

echo "Phase 1 complete"

# Phase 2: Jail Infrastructure
echo ""
echo "[PHASE 2] Jail Infrastructure (5 Jails)"
echo "=========================================="

# Copy configurations
cp freebsd_jails/etc-rc.conf /etc/rc.conf
cp freebsd_jails/jail.conf /etc/jail.conf
cp freebsd_jails/pf.conf /etc/pf.conf

# Create jails
sh freebsd_jails/create-jails.sh

# Start services
service netif restart
service routing restart
service pf start
service jail start

echo "Phase 2 complete — 5 jails running"

# Phase 3: PostgreSQL Primary
echo ""
echo "[PHASE 3] PostgreSQL Primary (pgprimary)"
echo "=========================================="

jexec pgprimary env INFRA_DB_PASSWORD="$INFRA_DB_PASSWORD" REPLICATOR_PASSWORD="$REPLICATOR_PASSWORD" bash -c '
    pkg install -y postgresql17-server postgresql17-client

    # Initialize database
    /usr/local/bin/initdb -D /var/db/postgres/data17 -U postgres -E UTF8 -A md5

    # Copy configurations
    cp /mnt/postgresql/postgresql.conf /var/db/postgres/data17/
    cp /mnt/postgresql/pg_hba.conf /var/db/postgres/data17/

    # Create WAL archive directory
    mkdir -p /var/db/postgres/wal_archive
    chown -R postgres:postgres /var/db/postgres/wal_archive

    # Create log directory
    mkdir -p /var/log/postgresql
    chown postgres:postgres /var/log/postgresql

    # Start PostgreSQL
    sysrc postgresql_enable="YES"
    service postgresql start

    # Wait for PostgreSQL to be ready
    sleep 3

    # Create database and users (passwords come from the environment)
    sh /mnt/postgresql/create-db-users.sh
'

echo "Phase 3 complete — Primary ready"

# Phase 4: PostgreSQL Secondary (Replica)
echo ""
echo "[PHASE 4] PostgreSQL Secondary (pgsecondary) — Streaming Replication"
echo "=========================================="

jexec pgsecondary env REPLICATOR_PASSWORD="$REPLICATOR_PASSWORD" bash -c '
    pkg install -y postgresql17-server postgresql17-client

    # Run replica setup
    sh /mnt/postgresql/setup-replica.sh
'

echo "Phase 4 complete — Replica streaming from primary"

# Phase 5: Django Application Nodes
echo ""
echo "[PHASE 5] Django Application Nodes (app1 & app2)"
echo "=========================================="

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

for node in app1 app2; do
    echo "  Deploying to $node..."

    # Copy the node setup script into the jail, then run it there
    cp "$SCRIPT_DIR/setup-app-node.sh" "/jails/$node/tmp/setup-app-node.sh"
    jexec "$node" env NODE_NAME="$node" \
        INFRA_DB_PASSWORD="$INFRA_DB_PASSWORD" \
        DJANGO_SECRET_KEY="$DJANGO_SECRET_KEY" \
        DJANGO_ADMIN_PASSWORD="$DJANGO_ADMIN_PASSWORD" \
        sh /tmp/setup-app-node.sh
    rm -f "/jails/$node/tmp/setup-app-node.sh"
done

echo "Phase 5 complete — Django nodes running"

# Phase 6: NGINX Load Balancer
echo ""
echo "[PHASE 6] NGINX Load Balancer (nginx)"
echo "=========================================="

jexec nginx bash -c '
    pkg install -y nginx

    # Generate SSL certificates
    sh /mnt/nginx/generate-ssl.sh

    # Copy NGINX config
    cp /mnt/nginx/nginx.conf /usr/local/etc/nginx/nginx.conf

    # Create static files directory and mount
    mkdir -p /home/django/app/staticfiles

    # Start NGINX
    sysrc nginx_enable="YES"
    service nginx start
'

echo "Phase 6 complete — NGINX load balancer running"

# Phase 7: Replication Validation
echo ""
echo "[PHASE 7] Replication Validation"
echo "=========================================="

sh postgresql/validate-replication.sh

echo "Phase 7 complete"

# Phase 8: Final Validation
echo ""
echo "[PHASE 8] Final Application Validation"
echo "=========================================="

echo "Testing health endpoint..."
curl -k -s https://192.168.56.10:4443/api/health/ | python -m json.tool || echo "Health check failed"

echo ""
echo "Testing main application..."
curl -k -s -o /dev/null -w "HTTP %{http_code} — Response time: %{time_total}s\n" \
    https://192.168.56.10:4443/

echo ""
echo "Testing load balancer distribution..."
for i in 1 2 3 4 5; do
    response=$(curl -k -s https://192.168.56.10:4443/api/health/)
    hostname=$(echo "$response" | grep -o '"hostname": "[^"]*"' | cut -d'"' -f4)
    echo "  Request $i → $hostname"
done

echo ""
echo "=========================================="
echo "  Deployment Complete!"
echo "=========================================="
echo ""
echo "Infrastructure Stack:"
echo "  NGINX Load Balancer: 192.168.56.10:4443 (SSL)"
echo "  Django App Node 1:   192.168.56.11:8000"
echo "  Django App Node 2:   192.168.56.12:8000"
echo "  PostgreSQL Primary:  192.168.56.13:5432"
echo "  PostgreSQL Replica:   192.168.56.14:5432 (Hot Standby)"
echo ""
echo "Access your application:"
echo "  https://localhost:4443 (from host machine)"
echo "  https://192.168.56.10:4443 (from VM)"
echo ""
echo "Admin Panel: https://localhost:4443/admin/"
echo "  Username: admin"
echo "  Password: the value of DJANGO_ADMIN_PASSWORD in lab.env"
echo ""
echo "Logs: tail -f $LOG_FILE"
echo ""
echo "Run validation anytime:"
echo "  sh scripts/quick-validate.sh"
echo "  sh postgresql/validate-replication.sh"
