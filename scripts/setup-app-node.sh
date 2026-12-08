#!/bin/sh
# Sets up one Django application node. Run inside the app1 or app2 jail.
# Required environment variables:
#   NODE_NAME (app1 or app2), INFRA_DB_PASSWORD, DJANGO_SECRET_KEY, DJANGO_ADMIN_PASSWORD

: "${NODE_NAME:?Set NODE_NAME to app1 or app2}"
: "${INFRA_DB_PASSWORD:?Set INFRA_DB_PASSWORD before running}"
: "${DJANGO_SECRET_KEY:?Set DJANGO_SECRET_KEY before running}"
: "${DJANGO_ADMIN_PASSWORD:?Set DJANGO_ADMIN_PASSWORD before running}"

set -e

pkg install -y python311 py311-pip py311-virtualenv py311-psycopg2 git

# Create the django user and virtual environment
id django >/dev/null 2>&1 || pw useradd -n django -d /home/django -s /bin/bash -m
su - django -c 'python3.11 -m venv /home/django/venv'

# Copy the application and install its requirements
[ -d /home/django/app ] || cp -r /mnt/django_infra_tester /home/django/app
chown -R django:django /home/django/app
su - django -c 'cd /home/django/app && . ../venv/bin/activate && pip install -r requirements.txt'

# Write the application settings file (readable only by the django user)
cat > /home/django/app/.env << ENVEOF
SECRET_KEY=$DJANGO_SECRET_KEY
DEBUG=False
ALLOWED_HOSTS=localhost,192.168.56.10,192.168.56.11,192.168.56.12
DB_HOST=192.168.56.13
DB_PORT=5432
DB_NAME=infra_tester
DB_USER=infra_user
DB_PASSWORD=$INFRA_DB_PASSWORD
ENVEOF
chown django:django /home/django/app/.env
chmod 600 /home/django/app/.env

# Database migrations and the admin user run on app1 only
if [ "$NODE_NAME" = "app1" ]; then
    su - django -c 'cd /home/django/app && . ../venv/bin/activate && python manage.py collectstatic --noinput && python manage.py migrate'
    su - django -c "cd /home/django/app && . ../venv/bin/activate && DJANGO_SUPERUSER_PASSWORD='$DJANGO_ADMIN_PASSWORD' python manage.py createsuperuser --noinput --username admin --email admin@lab.local" || echo "Superuser may already exist"
fi

# Gunicorn configuration and service
cp /mnt/gunicorn/gunicorn.conf.py /home/django/app/
cp /mnt/gunicorn/gunicorn /usr/local/etc/rc.d/
chmod +x /usr/local/etc/rc.d/gunicorn

# app2 listens on its own address (FreeBSD sed needs an empty suffix after -i)
if [ "$NODE_NAME" = "app2" ]; then
    sed -i '' 's/192.168.56.11:8000/192.168.56.12:8000/' /home/django/app/gunicorn.conf.py
fi

mkdir -p /var/log/gunicorn
chown django:django /var/log/gunicorn

sysrc gunicorn_enable="YES"
service gunicorn start
