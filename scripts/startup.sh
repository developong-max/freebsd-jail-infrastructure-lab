#!/bin/sh
# Startup script for InfraTester Lab
# Run after FreeBSD VM reboot
# Starts all 5 jails and their services

echo "Starting InfraTester Lab services (5 jails)..."

# Start jails
service jail start

# Wait for jails to initialize
sleep 5

# Start PostgreSQL (primary first, then replica)
jexec pgprimary service postgresql start
sleep 3
jexec pgsecondary service postgresql start
sleep 2

# Start Django app nodes
jexec app1 service gunicorn start
jexec app2 service gunicorn start
sleep 2

# Start NGINX (last, after backends are ready)
jexec nginx service nginx start

echo ""
echo "All services started."
echo "Access: https://localhost:4443"
echo ""
echo "Jail Status:"
jls
