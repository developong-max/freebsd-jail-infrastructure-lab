#!/bin/sh
# PostgreSQL Primary Setup Script
# Run inside pgprimary jail

# Required environment variables: INFRA_DB_PASSWORD, REPLICATOR_PASSWORD
: "${INFRA_DB_PASSWORD:?Set INFRA_DB_PASSWORD before running}"
: "${REPLICATOR_PASSWORD:?Set REPLICATOR_PASSWORD before running}"

echo "=== PostgreSQL 17 Primary Setup ==="

# Initialize database (if not already done)
if [ ! -d "/var/db/postgres/data17" ]; then
    echo "Initializing PostgreSQL database..."
    /usr/local/bin/initdb -D /var/db/postgres/data17 -U postgres -E UTF8 -A md5
fi

# Copy configuration files
cp /usr/local/share/postgresql/postgresql.conf.sample /var/db/postgres/data17/postgresql.conf
cp /usr/local/share/postgresql/pg_hba.conf.sample /var/db/postgres/data17/pg_hba.conf

# Apply custom configurations (append to generated files)
cat >> /var/db/postgres/data17/postgresql.conf << 'EOF'

# === Custom InfraTester Lab Configuration ===
listen_addresses = '192.168.56.13'
port = 5432
max_connections = 100
shared_buffers = 256MB
wal_level = replica
max_wal_senders = 10
wal_keep_size = 1GB
max_replication_slots = 10
hot_standby = on
logging_collector = on
log_directory = '/var/log/postgresql'
log_filename = 'postgresql-%Y-%m-%d_%H%M%S.log'
EOF

cat >> /var/db/postgres/data17/pg_hba.conf << 'EOF'

# === InfraTester Lab Access Rules ===
host    infra_tester    infra_user      192.168.56.11/32        md5
host    infra_tester    infra_user      192.168.56.12/32        md5
host    replication     replicator      192.168.56.0/24         md5
EOF

# Create log directory
mkdir -p /var/log/postgresql
chown postgres:postgres /var/log/postgresql

# Start PostgreSQL
sysrc postgresql_enable="YES"
service postgresql start

# Wait for PostgreSQL to be ready
sleep 3

# Create application database and users (passwords come from the environment)
echo "Creating database and users..."
sh "$(dirname "$0")/create-db-users.sh"

echo ""
echo "=== Setup Complete ==="
echo "Database: infra_tester"
echo "App User: infra_user"
echo "Replica User: replicator"
echo ""
echo "Test connection:"
echo "  psql -h 192.168.56.13 -U infra_user -d infra_tester"
