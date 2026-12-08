#!/bin/sh
# ============================================================
# PostgreSQL Secondary (Replica) Setup Script
# Run inside pgsecondary jail (192.168.56.14)
# ============================================================

set -e

PRIMARY_HOST="192.168.56.13"
REPLICATOR_PASS="${REPLICATOR_PASSWORD:?Set REPLICATOR_PASSWORD before running}"
DATA_DIR="/var/db/postgres/data17"
WAL_ARCHIVE="/var/db/postgres/wal_archive"

echo "=========================================="
echo "  PostgreSQL 17 Replica Setup"
echo "  Primary: $PRIMARY_HOST"
echo "  Replica: $(hostname)"
echo "=========================================="

# Install PostgreSQL
pkg install -y postgresql17-server postgresql17-client

# Create directories
mkdir -p "$DATA_DIR"
mkdir -p "$WAL_ARCHIVE"
chown -R postgres:postgres /var/db/postgres

# Stop PostgreSQL if running (shouldn't be, but just in case)
service postgresql stop 2>/dev/null || true

# Clean old data
rm -rf "$DATA_DIR"/*

echo ""
echo "[1/5] Taking base backup from primary..."
su - postgres -c "/usr/local/bin/pg_basebackup \
    -h $PRIMARY_HOST \
    -U replicator \
    -D $DATA_DIR \
    -P \
    -R \
    -X stream \
    -c fast \
    --wal-method=stream"

echo ""
echo "[2/5] Configuring replica settings..."

# Copy replica-specific config
cp /mnt/postgresql/postgresql-replica.conf "$DATA_DIR/postgresql.conf"
cp /mnt/postgresql/pg_hba-replica.conf "$DATA_DIR/pg_hba.conf"

# Create standby.signal (tells PostgreSQL to start in recovery mode)
touch "$DATA_DIR/standby.signal"
chown postgres:postgres "$DATA_DIR/standby.signal"

echo ""
echo "[3/5] Setting up recovery parameters..."

# The -R flag in pg_basebackup already creates postgresql.auto.conf
# with primary_conninfo, but let's verify and enhance it
cat >> "$DATA_DIR/postgresql.auto.conf" << EOF

# Replication settings
primary_conninfo = 'host=$PRIMARY_HOST port=5432 user=replicator password=$REPLICATOR_PASS application_name=pgsecondary'
recovery_target_timeline = 'latest'
EOF

chown postgres:postgres "$DATA_DIR/postgresql.auto.conf"

echo ""
echo "[4/5] Creating log directory..."
mkdir -p /var/log/postgresql
chown postgres:postgres /var/log/postgresql

echo ""
echo "[5/5] Starting PostgreSQL as hot standby..."
sysrc postgresql_enable="YES"
service postgresql start

echo ""
echo "=========================================="
echo "  Replica Setup Complete!"
echo "=========================================="
echo ""

# Wait for PostgreSQL to start
sleep 3

echo "[Validation] Checking replication status..."
echo ""

# Check if in recovery mode
echo "In recovery mode:"
su - postgres -c "psql -c \"SELECT pg_is_in_recovery();\"" || echo "Could not check recovery status"

# Check replication lag
echo ""
echo "Replication lag:"
su - postgres -c "psql -c \"SELECT EXTRACT(EPOCH FROM (now() - pg_last_xact_replay_timestamp())) AS lag_seconds;\"" || echo "Could not check lag"

# Check last received WAL
echo ""
echo "Last received WAL:"
su - postgres -c "psql -c \"SELECT pg_last_wal_receive_lsn();\"" || echo "Could not check WAL"

# Check last replayed WAL
echo ""
echo "Last replayed WAL:"
su - postgres -c "psql -c \"SELECT pg_last_wal_replay_lsn();\"" || echo "Could not check replay"

echo ""
echo "=========================================="
echo "  Replica is now running in hot standby"
echo "  Read-only queries are supported"
echo "=========================================="
