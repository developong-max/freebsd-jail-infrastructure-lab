#!/bin/sh
# Validate PostgreSQL configuration and connectivity
# Includes replication validation

echo "=== PostgreSQL Validation ==="

echo ""
echo "1. PostgreSQL Process:"
ps aux | grep postgres | grep -v grep

echo ""
echo "2. Listening Ports:"
sockstat -4 -l | grep 5432

echo ""
echo "3. Primary Replication Status:"
jexec pgprimary su - postgres -c "psql -c \"SELECT pg_is_in_recovery();\"" 2>/dev/null || echo "Cannot check recovery status"

echo ""
echo "4. Connected Replicas:"
jexec pgprimary su - postgres -c "psql -c \"
    SELECT client_addr, state, sent_lsn, write_lsn, flush_lsn, replay_lsn 
    FROM pg_stat_replication;
\"" 2>/dev/null || echo "No replicas connected or not primary"

echo ""
echo "5. Secondary Status:"
jexec pgsecondary su - postgres -c "psql -c \"
    SELECT 
        pg_is_in_recovery() AS in_recovery,
        pg_last_wal_receive_lsn() AS last_received,
        pg_last_wal_replay_lsn() AS last_replayed,
        EXTRACT(EPOCH FROM (now() - pg_last_xact_replay_timestamp())) AS lag_seconds;
\"" 2>/dev/null || echo "Secondary not running or not configured"

echo ""
echo "6. Database Connectivity Test:"
psql -h 192.168.56.13 -U infra_user -d infra_tester -c "SELECT 1 AS connected;" 2>/dev/null || echo "Primary connection failed"
psql -h 192.168.56.14 -U infra_user -d infra_tester -c "SELECT 1 AS connected;" 2>/dev/null || echo "Secondary connection failed"

echo ""
echo "7. Database Tables:"
psql -h 192.168.56.13 -U infra_user -d infra_tester -c "\dt" 2>/dev/null || echo "Cannot list tables"

echo ""
echo "For full replication validation, run: validate-replication.sh"
