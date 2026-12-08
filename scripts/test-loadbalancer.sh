#!/bin/sh
# Test NGINX load balancing across backend nodes

echo "=========================================="
echo "  Load Balancer Test"
echo "  Making 20 requests to verify distribution"
echo "=========================================="

echo ""
echo "Request distribution:"
for i in $(seq 1 20); do
    response=$(curl -k -s https://192.168.56.10:4443/api/health/)
    hostname=$(echo "$response" | grep -o '"hostname": "[^"]*"' | cut -d'"' -f4)
    echo "  Request $i → $hostname"
done

echo ""
echo "Backend summary:"
echo "  (Check which nodes handled requests)"

echo ""
echo "NGINX upstream status:"
jexec nginx nginx -s reload 2>/dev/null || true
jexec nginx tail -5 /var/log/nginx/access.log | grep upstream
