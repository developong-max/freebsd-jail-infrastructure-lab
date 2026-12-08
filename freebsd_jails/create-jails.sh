#!/bin/sh
# Create FreeBSD Jails for InfraTester Lab
# Run on FreeBSD host (inside VirtualBox VM)
# Creates 5 jails: nginx, app1, app2, pgprimary, pgsecondary

set -e

JAIL_BASE="/jails"
RELEASE_URL="https://download.freebsd.org/ftp/releases/amd64/amd64/14.4-RELEASE/base.txz"
BASE_TXZ="/tmp/base.txz"

echo "=== InfraTester Jail Creation (5 Jails) ==="

# Download base system if not present
if [ ! -f "$BASE_TXZ" ]; then
    echo "Downloading FreeBSD 14.4-RELEASE base..."
    fetch "$RELEASE_URL" -o "$BASE_TXZ"
fi

# Create jail directories
echo "Creating jail directories..."
mkdir -p $JAIL_BASE/nginx
mkdir -p $JAIL_BASE/app1
mkdir -p $JAIL_BASE/app2
mkdir -p $JAIL_BASE/pgprimary
mkdir -p $JAIL_BASE/pgsecondary

# Extract base system to each jail
echo "Extracting base system to jails..."
for jail in nginx app1 app2 pgprimary pgsecondary; do
    echo "  → $jail"
    tar -xf "$BASE_TXZ" -C "$JAIL_BASE/$jail"

    # Copy DNS resolver
    cp /etc/resolv.conf "$JAIL_BASE/$jail/etc/"

    # Create basic rc.conf for jail
    cat > "$JAIL_BASE/$jail/etc/rc.conf" << EOF
hostname="$jail"
sendmail_enable="NONE"
syslogd_flags="-ss"
EOF

    # Create fstab for each jail
    touch "/etc/fstab.$jail"
done

# Special configuration for nginx jail (mount static files)
cat > "/etc/fstab.nginx" << 'EOF'
/jails/app1/home/django/app/staticfiles /jails/nginx/home/django/app/staticfiles nullfs ro 0 0
EOF

echo ""
echo "=== Jail Creation Complete ==="
echo "Jails created: nginx, app1, app2, pgprimary, pgsecondary"
echo ""
echo "Next steps:"
echo "  1. Copy /etc/jail.conf to host"
echo "  2. Run: service jail start"
echo "  3. Install packages in each jail"
echo "  4. Setup PostgreSQL primary first, then secondary"
