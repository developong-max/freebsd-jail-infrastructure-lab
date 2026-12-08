#!/bin/sh
# Quick validation of all infrastructure components
# Includes PostgreSQL streaming replication

echo "=========================================="
echo "  InfraTester Lab — Quick Validation"
echo "  5 Jails + Streaming Replication"
echo "=========================================="

# Color codes
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m'

check_service() {
    local name=$1
    local cmd=$2

    if eval "$cmd" >/dev/null 2>&1; then
        echo "${GREEN}${NC} $name"
        return 0
    else
        echo "${RED}${NC} $name"
        return 1
    fi
}

echo ""
echo "[Jails — 5 Total]"
check_service "Jail: nginx" "jls | grep -q nginx"
check_service "Jail: app1" "jls | grep -q app1"
check_service "Jail: app2" "jls | grep -q app2"
check_service "Jail: pgprimary" "jls | grep -q pgprimary"
check_service "Jail: pgsecondary" "jls | grep -q pgsecondary"

echo ""
echo "[Services]"
check_service "PostgreSQL Primary" "jexec pgprimary sockstat -4 -l | grep -q 5432"
check_service "PostgreSQL Replica" "jexec pgsecondary sockstat -4 -l | grep -q 5432"
check_service "Gunicorn App1" "jexec app1 sockstat -4 -l | grep -q 8000"
check_service "Gunicorn App2" "jexec app2 sockstat -4 -l | grep -q 8000"
check_service "NGINX" "jexec nginx sockstat -4 -l | grep -q 4443"

echo ""
echo "[Network]"
check_service "Ping NGINX (192.168.56.10)" "ping -c 1 -t 2 192.168.56.10"
check_service "Ping App1 (192.168.56.11)" "ping -c 1 -t 2 192.168.56.11"
check_service "Ping App2 (192.168.56.12)" "ping -c 1 -t 2 192.168.56.12"
check_service "Ping PG Primary (192.168.56.13)" "ping -c 1 -t 2 192.168.56.13"
check_service "Ping PG Replica (192.168.56.14)" "ping -c 1 -t 2 192.168.56.14"

echo ""
echo "[Application]"
check_service "Health API" "curl -k -s -o /dev/null -w '%{http_code}' https://192.168.56.10:4443/api/health/ | grep -q 200"
check_service "Main App" "curl -k -s -o /dev/null -w '%{http_code}' https://192.168.56.10:4443/ | grep -q 200"
check_service "Static Files" "curl -k -s -o /dev/null -w '%{http_code}' https://192.168.56.10:4443/static/ | grep -q 200"

echo ""
echo "[Database]"
check_service "PostgreSQL Primary Connection" "psql -h 192.168.56.13 -U infra_user -d infra_tester -c 'SELECT 1' >/dev/null 2>&1"
check_service "PostgreSQL Replica Connection" "psql -h 192.168.56.14 -U infra_user -d infra_tester -c 'SELECT 1' >/dev/null 2>&1"

echo ""
echo "[Replication]"
check_service "Primary not in recovery" "jexec pgprimary su - postgres -c "psql -c 'SELECT pg_is_in_recovery();'" | grep -q f"
check_service "Replica in recovery" "jexec pgsecondary su - postgres -c "psql -c 'SELECT pg_is_in_recovery();'" | grep -q t"
check_service "Replica connected to primary" "jexec pgprimary su - postgres -c "psql -c 'SELECT count(*) FROM pg_stat_replication;'" | grep -q '[1-9]'"

echo ""
echo "=========================================="
echo "  Validation Complete"
echo "=========================================="
