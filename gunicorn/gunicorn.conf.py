"""
Gunicorn configuration for InfraTester Django Application
DevSecOps Lab — FreeBSD Jail Deployment
"""
import os
import multiprocessing

# Server socket
bind = "192.168.56.11:8000"  # Change to 192.168.56.12:8000 for app2
backlog = 2048

# Worker processes
workers = multiprocessing.cpu_count() * 2 + 1  # 4-5 workers typical
worker_class = "sync"
worker_connections = 1000
max_requests = 1000
max_requests_jitter = 50

# Timeout settings
timeout = 30
keepalive = 2
graceful_timeout = 30

# Logging
accesslog = "/var/log/gunicorn/access.log"
errorlog = "/var/log/gunicorn/error.log"
loglevel = "info"
access_log_format = '%(h)s %(l)s %(u)s %(t)s "%(r)s" %(s)s %(b)s "%(f)s" "%(a)s" %(D)s'

# Process naming
proc_name = "infra_tester"

# Server mechanics
daemon = False
pidfile = "/var/run/gunicorn.pid"

# SSL (handled by NGINX, not Gunicorn)
forwarded_allow_ips = "192.168.56.10"  # Trust NGINX proxy
secure_scheme_headers = {
    'X-FORWARDED-PROTOCOL': 'ssl',
    'X-FORWARDED-PROTO': 'https',
    'X-FORWARDED-SSL': 'on'
}

# Preload application for memory efficiency
preload_app = True

# User/Group (must match jail user)
user = "django"
group = "django"

# Server hooks
def on_starting(server):
    """Called just before the master process is initialized."""
    pass

def on_reload(server):
    """Called when receiving SIGHUP."""
    pass

def when_ready(server):
    """Called just after the server is started."""
    pass

def worker_int(worker):
    """Called when a worker receives SIGINT or SIGQUIT."""
    pass

def worker_abort(worker):
    """Called when a worker receives SIGABRT."""
    pass
