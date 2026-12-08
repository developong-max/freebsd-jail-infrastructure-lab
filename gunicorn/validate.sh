#!/bin/sh
# Validate Gunicorn configuration and test Django app

echo "=== Gunicorn Configuration Check ==="
cd /home/django/app
source /home/django/venv/bin/activate

# Test Django settings
echo "Testing Django settings..."
python manage.py check --deploy 2>/dev/null || echo " Deployment warnings (expected in lab)"

# Test database connection
echo ""
echo "Testing database connection..."
python -c "
import django
django.setup()
from django.db import connection
with connection.cursor() as c:
    c.execute('SELECT 1')
    print('Database connection OK')
" || echo "Database connection failed"

# Test Gunicorn config
echo ""
echo "Validating Gunicorn config..."
gunicorn --check-config --config /home/django/app/gunicorn.conf.py infra_tester.wsgi:application

echo ""
echo "=== Gunicorn Status ==="
service gunicorn status 2>/dev/null || echo "Gunicorn service not running"

echo ""
echo "=== Listening Ports ==="
sockstat -4 -l | grep 8000
