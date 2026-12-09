# Troubleshooting Notes & Lessons Learned

## Issue Log

### Issue 1: VirtualBox Port Forwarding Not Working
**Symptom**: Cannot access https://localhost:4443 from host machine
**Root Cause**: Port forwarding rule not configured or VM name incorrect
**Resolution**:
```bash
# Verify VM name
VBoxManage list vms

# Add port forwarding
VBoxManage modifyvm "FreeBSD-Infra-Lab" --natpf1 "nginx_ssl,tcp,,4443,,4443"
VBoxManage modifyvm "FreeBSD-Infra-Lab" --natpf1 "ssh,tcp,,2222,,22"

# Verify
VBoxManage showvminfo "FreeBSD-Infra-Lab" | grep "NIC 1 Rule"
```
**Lesson**: Always verify port forwarding rules before troubleshooting application layer.

### Issue 2: Jails Cannot Reach Internet
**Symptom**: `pkg install` fails inside jails
**Root Cause**: NAT not configured for jail traffic
**Resolution**:
```bash
# Enable pf and configure NAT
cat > /etc/pf.conf << 'EOF'
ext_if = "em0"
nat on $ext_if from { 192.168.56.0/24 } to any -> ($ext_if)
EOF

sysrc pf_enable="YES"
service pf start
```
**Lesson**: Jails need NAT through pf to access internet via NAT adapter.

### Issue 3: PostgreSQL Permission Denied
**Symptom**: Django cannot connect to database
**Root Cause**: pg_hba.conf does not allow jail IPs
**Resolution**:
```bash
# Add to /var/db/postgres/data17/pg_hba.conf
host    infra_tester    infra_user      192.168.56.11/32        md5
host    infra_tester    infra_user      192.168.56.12/32        md5

# Reload PostgreSQL
jexec pgprimary service postgresql reload
```
**Lesson**: Always verify pg_hba.conf after jail IP changes.

### Issue 4: Static Files 404
**Symptom**: CSS/JS not loading, page unstyled
**Root Cause**: nullfs mount not working or static files not collected
**Resolution**:
```bash
# Collect static files in app1
jexec app1 bash
su - django
cd /home/django/app
source ../venv/bin/activate
python manage.py collectstatic --noinput

# Verify mount in nginx jail
jexec nginx ls -la /home/django/app/staticfiles/

# If empty, remount
umount /jails/nginx/home/django/app/staticfiles
mount -t nullfs /jails/app1/home/django/app/staticfiles /jails/nginx/home/django/app/staticfiles
```
**Lesson**: Static files must be collected before nullfs mount.

### Issue 5: Gunicorn Workers Dying
**Symptom**: 502 errors, workers not responding
**Root Cause**: Database connection pool exhausted or memory limits
**Resolution**:
```bash
# Check Gunicorn logs
jexec app1 tail -50 /var/log/gunicorn/error.log

# Reduce workers if memory constrained
# Edit /home/django/app/gunicorn.conf.py
workers = 2  # Instead of CPU count * 2 + 1

# Restart Gunicorn
jexec app1 service gunicorn restart
```
**Lesson**: Monitor memory usage in jails, adjust workers accordingly.

### Issue 6: SSL Certificate Warning
**Symptom**: Browser shows certificate warning
**Root Cause**: Self-signed certificate
**Resolution**:
- Accept certificate in browser for lab use
- For production, use Let's Encrypt:
```bash
pkg install -y py311-certbot-nginx
certbot --nginx -d yourdomain.com
```
**Lesson**: Self-signed certs are fine for lab, never for production.

### Issue 7: Jail Startup Failure
**Symptom**: `service jail start` fails
**Root Cause**: Missing jail directories or corrupted base system
**Resolution**:
```bash
# Check jail directories
ls -la /jails/

# Recreate if missing
mkdir -p /jails/nginx /jails/app1 /jails/app2 /jails/pgprimary

# Re-extract base system
fetch https://download.freebsd.org/ftp/releases/amd64/amd64/14.1-RELEASE/base.txz -o /tmp/base.txz
for jail in nginx app1 app2 pgprimary; do
    tar -xf /tmp/base.txz -C /jails/$jail
    cp /etc/resolv.conf /jails/$jail/etc/
done
```
**Lesson**: Always verify jail directory structure before starting.

## Performance Tuning Notes

### NGINX
- `worker_processes auto` — matches CPU cores
- `keepalive 32` — maintains persistent connections to backends
- `least_conn` — distributes load to least busy backend

### Gunicorn
- Workers = CPU cores * 2 + 1 (adjust for memory)
- `max_requests = 1000` — prevents memory leaks
- `worker_class = sync` — simple, reliable for this workload

### PostgreSQL
- `shared_buffers = 256MB` — 25% of available RAM
- `effective_cache_size = 768MB` — helps query planner
- `wal_keep_size = 1GB` — ensures replicas can catch up

## Monitoring Preparation

### Health Check Endpoint
```bash
# Automated monitoring
curl -k -s https://localhost:4443/api/health/ | jq '.status'
```

### Log Aggregation
```bash
# Centralize logs from all jails
mkdir -p /var/log/centralized
ln -s /jails/nginx/var/log/nginx /var/log/centralized/nginx
ln -s /jails/app1/var/log/gunicorn /var/log/centralized/app1
ln -s /jails/app2/var/log/gunicorn /var/log/centralized/app2
ln -s /jails/pgprimary/var/log/postgresql /var/log/centralized/postgresql
```

### Key Metrics to Monitor
- Request latency (NGINX access logs)
- Backend response time (Gunicorn logs)
- Database connection count (PostgreSQL stats)
- Replication lag (pg_stat_replication)
- Jail resource usage (top, vmstat)

## Operational Discipline

### Before Every Deployment
1. Backup current configuration
2. Test in staging environment first
3. Document changes in change log
4. Have rollback plan ready

### After Deployment
1. Run validation scripts
2. Check all logs for errors
3. Verify monitoring alerts
4. Document any issues encountered

### Maintenance Windows
- Schedule during low-traffic periods
- Notify stakeholders
- Have rollback procedure tested
- Document post-maintenance verification

## Lessons Learned Summary

1. **Jail networking is the hardest part** — get networking right before anything else
2. **Static files are easy to forget** — always collectstatic before deployment
3. **Logs are your best friend** — centralize and monitor them
4. **SSL is non-negotiable** — even in lab, practice proper SSL
5. **Document everything** — future you will thank present you
6. **Test failover scenarios** — don't wait for production to find issues
7. **Keep it simple** — complex architectures fail in complex ways

---

## Problems met during the December 2026 re-test

### Gunicorn not running after a long idle period

**Symptom.** `sockstat -4 -l | grep 8000` showed nothing for app1 and app2, although `jls` listed all five jails. `service gunicorn status` inside a jail reported that the gunicorn service does not exist.

**Cause.** Gunicorn had been installed for the django user (in `/home/django/.local/bin`) and no rc.d service was registered, so nothing restarted it after the jails were stopped.

**Fix.** Start it by hand in each jail, then check the health endpoint:

```sh
sudo jexec app1 su - django -c '/home/django/.local/bin/gunicorn --chdir /home/django/app --bind 192.168.56.11:8000 --daemon infra_tester.wsgi:application'
curl -s http://192.168.56.11:8000/api/health/
```

Repeat for app2 with `192.168.56.12`. The permanent fix is the rc.d script `gunicorn/gunicorn`, described in the next entry.

### Service script runs Gunicorn as root and fails with ModuleNotFoundError

**Symptom.** After installing the rc.d script, `service gunicorn start` printed `ModuleNotFoundError: No module named 'gunicorn'`, although Gunicorn imported correctly when started as the django user.

**Cause.** The script used a variable named `gunicorn_program`. In FreeBSD's `rc.subr`, `${name}_program` replaces the command that the service runs, so Gunicorn itself was executed as root, with the options meant for `daemon(8)`. Root cannot see the django user's package folder. The names `${name}_user`, `${name}_chdir` and `${name}_env` are reserved in the same way.

**How it was found.** Running the script with `sh -x` printed the exact command line, which began with the Gunicorn path instead of `/usr/sbin/daemon`.

**Fix.** The settings variables were renamed to `gunicorn_bin` and `gunicorn_runas`. After the change, `service gunicorn start` returned cleanly, the status showed a running process, and the service came back by itself after `service jail restart app1` and `service jail restart app2`.

### Forgotten password for the postgres database user

**Symptom.** `psql` as `postgres` failed with "password authentication failed". Every rule in `pg_hba.conf`, including the local one, used md5.

**Fix.** The data folder of the running server was found with `ps -axww`. Then:

1. Back up `pg_hba.conf`.
2. Add the line `local all postgres trust` at the very top of the file. The first matching rule wins, so a line at the bottom would never be reached.
3. Reload with `pg_ctl reload`, then set a new password with `\password postgres` in `psql`, which prompts without echoing it.
4. Restore the backup file, reload again, and confirm that a password is required.

The application user and the replication user were not affected.

### Browser shows ERR_CONNECTION_REFUSED on localhost:4443

**Cause.** The jail network is not reachable from the Windows host. The SSH tunnel had not been created, because the jail address and port had been typed into the PuTTY Session page.

**Fix.** Connect PuTTY to the host address on port 22. Under Connection, SSH, Tunnels, add source port `4443` with destination `192.168.56.10:4443`, press Add, and confirm that `L4443 192.168.56.10:4443` appears in the list before opening the session.

### The VM console types the wrong character for the pipe

The console typed a broken bar instead of `|`, so pipes failed. Using an SSH client such as PuTTY avoids the problem.
