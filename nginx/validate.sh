#!/bin/sh
# Validate NGINX configuration and test connectivity

echo "=== NGINX Configuration Validation ==="
nginx -t

echo ""
echo "=== Testing Backend Connectivity ==="
echo "Testing app1 (192.168.56.11:8000)..."
curl -s -o /dev/null -w "HTTP %{http_code} — Response time: %{time_total}s\n"     http://192.168.56.11:8000/api/health/ || echo "app1 unreachable"

echo "Testing app2 (192.168.56.12:8000)..."
curl -s -o /dev/null -w "HTTP %{http_code} — Response time: %{time_total}s\n"     http://192.168.56.12:8000/api/health/ || echo "app2 unreachable"

echo ""
echo "=== NGINX Status ==="
service nginx status

echo ""
echo "=== Listening Ports ==="
sockstat -4 -l | grep nginx
