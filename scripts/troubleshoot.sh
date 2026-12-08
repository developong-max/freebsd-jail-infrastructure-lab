#!/bin/sh
# Troubleshooting helper for InfraTester Lab

echo "=========================================="
echo "  InfraTester Lab — Troubleshooting"
echo "=========================================="

while true; do
    echo ""
    echo "Select issue:"
    echo "  1. Cannot access https://localhost:4443 from host"
    echo "  2. Jails won't start"
    echo "  3. PostgreSQL connection refused"
    echo "  4. Gunicorn workers failing"
    echo "  5. NGINX 502 Bad Gateway"
    echo "  6. Static files not loading"
    echo "  7. Full diagnostic dump"
    echo "  0. Exit"
    echo ""
    read -p "Choice: " choice

    case $choice in
        1)
            echo ""
            echo "[Issue 1] Port forwarding problem"
            echo "=========================================="
            echo "Check VirtualBox port forwarding:"
            VBoxManage showvminfo "FreeBSD-Infra-Lab" | grep "NIC 1 Rule"
            echo ""
            echo "Verify NGINX is listening in jail:"
            jexec nginx sockstat -4 -l | grep 4443 || echo "NGINX not listening on 4443"
            echo ""
            echo "Test from VM host:"
            curl -k -I https://192.168.56.10:4443/ 2>/dev/null | head -1 || echo "Cannot reach NGINX from VM"
            echo ""
            echo "Fix: Add port forward rule:"
            echo "  VBoxManage modifyvm "FreeBSD-Infra-Lab" --natpf1 "nginx_ssl,tcp,,4443,,4443""
            ;;

        2)
            echo ""
            echo "[Issue 2] Jail startup failure"
            echo "=========================================="
            echo "Jail status:"
            jls
            echo ""
            echo "Jail configuration:"
            cat /etc/jail.conf | head -30
            echo ""
            echo "Network aliases:"
            ifconfig em1 | grep alias
            echo ""
            echo "Jail directories:"
            ls -la /jails/
            echo ""
            echo "Fix: Ensure /jails/ directories exist and base.txz is extracted"
            ;;

        3)
            echo ""
            echo "[Issue 3] PostgreSQL connection refused"
            echo "=========================================="
            echo "PostgreSQL process:"
            jexec pgprimary ps aux | grep postgres
            echo ""
            echo "Listening ports:"
            jexec pgprimary sockstat -4 -l | grep 5432
            echo ""
            echo "pg_hba.conf:"
            jexec pgprimary cat /var/db/postgres/data17/pg_hba.conf | grep -v "^#" | grep -v "^$"
            echo ""
            echo "Firewall:"
            pfctl -sr | grep 5432
            echo ""
            echo "Fix: Check pg_hba.conf allows 192.168.56.11/32 and 192.168.56.12/32"
            ;;

        4)
            echo ""
            echo "[Issue 4] Gunicorn worker failures"
            echo "=========================================="
            for node in app1 app2; do
                echo "--- $node ---"
                jexec $node cat /var/log/gunicorn/error.log | tail -20
                echo ""
            done
            echo "Fix: Check .env file exists, database is reachable, static files collected"
            ;;

        5)
            echo ""
            echo "[Issue 5] NGINX 502 Bad Gateway"
            echo "=========================================="
            echo "NGINX error log:"
            jexec nginx tail -20 /var/log/nginx/error.log
            echo ""
            echo "Backend connectivity:"
            jexec nginx curl -s http://192.168.56.11:8000/api/health/ || echo "app1 unreachable"
            jexec nginx curl -s http://192.168.56.12:8000/api/health/ || echo "app2 unreachable"
            echo ""
            echo "Fix: Ensure Gunicorn is running on both app nodes"
            ;;

        6)
            echo ""
            echo "[Issue 6] Static files not loading"
            echo "=========================================="
            echo "Static files in app1:"
            jexec app1 ls -la /home/django/app/staticfiles/ | head -10
            echo ""
            echo "Static files in nginx:"
            jexec nginx ls -la /home/django/app/staticfiles/ | head -10
            echo ""
            echo "NGINX static location:"
            jexec nginx grep -A3 "location /static/" /usr/local/etc/nginx/nginx.conf
            echo ""
            echo "Fix: Ensure static files are collected and nullfs mount is working"
            ;;

        7)
            echo ""
            echo "[Issue 7] Full Diagnostic Dump"
            echo "=========================================="
            echo "--- System ---"
            uname -a
            echo ""
            echo "--- Network ---"
            ifconfig
            echo ""
            echo "--- Jails ---"
            jls
            echo ""
            echo "--- Processes ---"
            ps aux | grep -E "nginx|gunicorn|postgres" | grep -v grep
            echo ""
            echo "--- Ports ---"
            sockstat -4 -l
            echo ""
            echo "--- Firewall ---"
            pfctl -sr
            echo ""
            echo "--- Logs ---"
            tail -20 /var/log/messages
            ;;

        0)
            echo "Exiting..."
            exit 0
            ;;

        *)
            echo "Invalid choice"
            ;;
    esac
done
