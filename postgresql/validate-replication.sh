#!/bin/sh
# ============================================================
# PostgreSQL Replication Validation Script
# Tests both primary and secondary, verifies streaming replication
# ============================================================

echo "=========================================="
echo "  PostgreSQL Replication Validation"
echo "=========================================="

# Color codes
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

check_status() {
    local label=$1
    local cmd=$2

    if eval "$cmd" >/dev/null 2>&1; then
        echo "${GREEN}${NC} $label"
        return 0
    else
        echo "${RED}${NC} $label"
        return 1
    fi
}

echo ""
echo "[PRIMARY SERVER: 192.168.56.13]"
echo "=========================================="

# Primary process
check_status "PostgreSQL process running"     "jexec pgprimary ps aux | grep -v grep | grep -q postgres"

# Primary listening
check_status "Listening on port 5432"     "jexec pgprimary sockstat -4 -l | grep -q 5432"

# Primary not in recovery
check_status "Primary mode (not in recovery)"     "jexec pgprimary su - postgres -c "psql -c 'SELECT pg_is_in_recovery();'" | grep -q f"

# Replicas connected
check_status "Replica(s) connected"     "jexec pgprimary su - postgres -c "psql -c 'SELECT count(*) FROM pg_stat_replication;'" | grep -q '[1-9]'"

echo ""
echo "Primary replication details:"
jexec pgprimary su - postgres -c "psql -c \"
    SELECT 
        client_addr AS replica_ip,
        state,
        sent_lsn,
        write_lsn,
        flush_lsn,
        replay_lsn,
        write_lag,
        flush_lag,
        replay_lag
    FROM pg_stat_replication;
\"" 2>/dev/null || echo "  Could not retrieve replication stats"

echo ""
echo "[SECONDARY SERVER: 192.168.56.14]"
echo "=========================================="

# Secondary process
check_status "PostgreSQL process running"     "jexec pgsecondary ps aux | grep -v grep | grep -q postgres"

# Secondary listening
check_status "Listening on port 5432"     "jexec pgsecondary sockstat -4 -l | grep -q 5432"

# Secondary in recovery
check_status "Replica mode (in recovery)"     "jexec pgsecondary su - postgres -c "psql -c 'SELECT pg_is_in_recovery();'" | grep -q t"

# Can read from secondary
check_status "Read queries working"     "psql -h 192.168.56.14 -U infra_user -d infra_tester -c 'SELECT 1' >/dev/null 2>&1"

echo ""
echo "Secondary replication details:"
jexec pgsecondary su - postgres -c "psql -c \"
    SELECT 
        pg_is_in_recovery() AS in_recovery,
        pg_last_xact_replay_timestamp() AS last_replay,
        pg_last_wal_receive_lsn() AS last_received_wal,
        pg_last_wal_replay_lsn() AS last_replayed_wal,
        EXTRACT(EPOCH FROM (now() - pg_last_xact_replay_timestamp())) AS lag_seconds;
\"" 2>/dev/null || echo "  Could not retrieve replica stats"

echo ""
echo "[REPLICATION LAG TEST]"
echo "=========================================="

# Create a test record on primary and verify it appears on secondary
echo "Creating test record on primary..."
jexec pgprimary su - postgres -c "psql -d infra_tester -c \"
    INSERT INTO core_deployment (hostname, server_ip, deployment_environment, nginx_port, time_of_deployment, node_role, db_replica_status)
    VALUES ('replica-test', '192.168.56.99', 'testing', 4443, NOW(), 'secondary', 'replica-test');
\"" 2>/dev/null

sleep 2

echo "Checking if record replicated to secondary..."
REPLICATED=$(psql -h 192.168.56.14 -U infra_user -d infra_tester -t -c "
    SELECT COUNT(*) FROM core_deployment WHERE hostname = 'replica-test';
" 2>/dev/null | tr -d ' ')

if [ "$REPLICATED" = "1" ]; then
    echo "${GREEN}${NC} Replication working — test record found on secondary!"
else
    echo "${RED}${NC} Replication issue — test record not found on secondary"
fi

# Cleanup test record
echo "Cleaning up test record..."
jexec pgprimary su - postgres -c "psql -d infra_tester -c \"
    DELETE FROM core_deployment WHERE hostname = 'replica-test';
\"" 2>/dev/null

echo ""
echo "=========================================="
echo "  Validation Complete"
echo "=========================================="
