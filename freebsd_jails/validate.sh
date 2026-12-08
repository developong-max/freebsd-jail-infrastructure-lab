#!/bin/sh
# Validate Jail Infrastructure
# Checks all 5 jails: nginx, app1, app2, pgprimary, pgsecondary

echo "=== Jail Validation (5 Jails) ==="

echo ""
echo "1. Jail Status:"
jls

echo ""
echo "2. Jail Network Interfaces:"
for jail in nginx app1 app2 pgprimary pgsecondary; do
    echo "  $jail:"
    jexec $jail ifconfig 2>/dev/null | grep inet || echo "    (shares host interface)"
done

echo ""
echo "3. Jail Processes:"
for jail in nginx app1 app2 pgprimary pgsecondary; do
    echo "  $jail:"
    jexec $jail ps aux | head -5 || echo "    No processes or jail not running"
done

echo ""
echo "4. Network Connectivity Tests:"
echo "  Ping NGINX jail:"
ping -c 2 192.168.56.10 >/dev/null 2>&1 && echo "    192.168.56.10 reachable" || echo "    192.168.56.10 unreachable"

echo "  Ping App1 jail:"
ping -c 2 192.168.56.11 >/dev/null 2>&1 && echo "    192.168.56.11 reachable" || echo "    192.168.56.11 unreachable"

echo "  Ping App2 jail:"
ping -c 2 192.168.56.12 >/dev/null 2>&1 && echo "    192.168.56.12 reachable" || echo "    192.168.56.12 unreachable"

echo "  Ping PostgreSQL Primary:"
ping -c 2 192.168.56.13 >/dev/null 2>&1 && echo "    192.168.56.13 reachable" || echo "    192.168.56.13 unreachable"

echo "  Ping PostgreSQL Secondary:"
ping -c 2 192.168.56.14 >/dev/null 2>&1 && echo "    192.168.56.14 reachable" || echo "    192.168.56.14 unreachable"

echo ""
echo "5. Service Status in Jails:"
echo "  NGINX:"
jexec nginx service nginx status 2>/dev/null || echo "    Not running"

echo "  App1 Gunicorn:"
jexec app1 service gunicorn status 2>/dev/null || echo "    Not running"

echo "  App2 Gunicorn:"
jexec app2 service gunicorn status 2>/dev/null || echo "    Not running"

echo "  PostgreSQL Primary:"
jexec pgprimary service postgresql status 2>/dev/null || echo "    Not running"

echo "  PostgreSQL Secondary:"
jexec pgsecondary service postgresql status 2>/dev/null || echo "    Not running"
