# FreeBSD Jail Infrastructure Lab

A five-jail FreeBSD environment that runs a Django application behind an NGINX load balancer, with a PostgreSQL primary database and a standby that receives its changes by streaming replication. The lab practises service isolation with jails, HTTPS and load balancing, database replication, and scripted deployment and validation.

## Architecture

![Architecture diagram](docs/architecture.svg)

| Jail | Address | Role |
| --- | --- | --- |
| nginx | 192.168.56.10 | Terminates HTTPS on port 4443 and balances requests across the two application jails using the least-connections method |
| app1 | 192.168.56.11 | Django application served by Gunicorn on port 8000; also runs the database migrations |
| app2 | 192.168.56.12 | Second Django application node, served by Gunicorn on port 8000 |
| pgprimary | 192.168.56.13 | PostgreSQL primary database, accepting reads and writes |
| pgsecondary | 192.168.56.14 | PostgreSQL hot standby, receiving changes from the primary and answering read-only queries |

**How a request travels.** A browser connects to nginx over HTTPS. Nginx picks the application node with the fewest active connections and passes the request on. The Django application reads from and writes to the primary database. Every change made on the primary is streamed to the standby, so the standby holds a continuously updated copy.

## Evidence from the running lab

These screenshots were taken on 8 December 2026 on a FreeBSD 14.4-RELEASE-p6 virtual machine in VMware Workstation.

### Jails and services

![Running jails](docs/screenshots/jails-running.png)

`jls` lists the five jails, each with its own address and hostname on the 192.168.56.0/24 network.

![Listening services](docs/screenshots/jail-services-listening.png)

`sockstat` shows every service listening on its jail address: nginx on 4443, Gunicorn on 8000 in both application jails, and PostgreSQL on 5432 in both database jails.

### Load balancing and recovery

![Load balancer test](docs/screenshots/load-balancer-test.png)

Ten requests sent through nginx: five were answered by app1 and five by app2.

![One application node stopped](docs/screenshots/node-failure-test.png)

With Gunicorn stopped on app1, all four requests were answered by app2, so the site stayed available.

![Service restart on app1](docs/screenshots/service-restart-test-app1.png)

After `service jail restart app1`, Gunicorn starts by itself as a service, and the health check returns HTTP 200 from app1.

![Service restart on app2](docs/screenshots/service-restart-test-app2.png)

The same test on app2, followed by six requests through nginx that alternate between app2 and app1.

### Database replication

![Replication status](docs/screenshots/replication-status.png)

The primary reports one standby (192.168.56.14) in the streaming state, and the standby answers `t` to `pg_is_in_recovery()`, which confirms that it runs as a replica.

### The application

![Application dashboard](docs/screenshots/dashboard-home.png)

The dashboard, served through nginx: the node that handled the request (app1), its address, the database server, and `primary (1 replica(s))` for replication.

![Deployment records and API endpoints](docs/screenshots/dashboard-records-api.png)

The deployment records stored in the database, and the API endpoints the application provides.

![Django admin deployment records](docs/screenshots/admin-deployment-records.png)

The same records in the Django admin, which shows that the application reads from and writes to the PostgreSQL primary.

## Status and known gaps

- The checks and screenshots above come from the lab as it runs. The deployment scripts in this repository have been checked for syntax errors but have not yet been run end to end on a fresh FreeBSD host.
- The scripts install PostgreSQL 17. The lab used for the screenshots runs PostgreSQL 16, and the footer of the dashboard page is static text that still names version 17.
- Gunicorn runs as a service in both application jails and returns after a jail restart, as tested on 8 December 2026. In that lab it was installed for the django user and not in a virtual environment, so the lab's `rc.conf` sets `gunicorn_bin` to that path. `setup-app-node.sh` uses the service's default virtual environment path and has not been run on a fresh host. The service starts Gunicorn with command-line options, so `gunicorn.conf.py` is not used by it.
- The primary's log reports failed WAL archiving. Streaming replication is not affected, but the archive command needs fixing.

## The test application

InfraTester is a small Django application whose purpose is to exercise the infrastructure. It provides a dashboard, a health endpoint at `/api/health/` that the load balancer can check, and a Django admin panel. It exists to prove that requests, database writes and replication work across the whole stack.

## Repository layout

```
scripts/                 deployment and operations
  master-deploy.sh       runs the full deployment in phases
  setup-app-node.sh      sets up one Django node inside a jail
  quick-validate.sh      health check of all five jails
  test-loadbalancer.sh   shows requests being spread across the nodes
  startup.sh             starts the jails and services after a reboot
  troubleshoot.sh        interactive troubleshooting helper
freebsd_jails/           jail.conf, host rc.conf, pf.conf, jail creation script
nginx/                   nginx.conf and the self-signed certificate generator
gunicorn/                Gunicorn settings and the rc.d service script
postgresql/              primary and standby configuration, setup and validation scripts
django_infra_tester/     the Django application
docs/                    architecture diagram, deployment guide, troubleshooting notes
lab.env.example          template for the passwords used at deployment time
```

## How to deploy

You need a FreeBSD 14 host with root access, internet access for installing packages, and a network interface for the jail network.

The supplied `jail.conf`, `etc-rc.conf` and `pf.conf` use the interface names em0 and em1 and were written for a VirtualBox host-only network. If your hypervisor or interface names differ, adjust those files before you deploy.

1. Copy the project to the FreeBSD host, for example with `scp`.
2. Create your password file. It stays on the host and is ignored by Git:

   ```sh
   cd freebsd-jail-infrastructure-lab
   cp lab.env.example lab.env
   vi lab.env
   ```

   Replace each `change-me` value. Use only letters, digits and the characters `-`, `_` and `.`.
3. Run the deployment as root and keep a log:

   ```sh
   sh scripts/master-deploy.sh 2>&1 | tee -a /var/log/infra-lab-deploy.log
   ```

4. From the host, open `https://192.168.56.10:4443`. The browser warns about the certificate because it is self-signed.

The deployment runs in eight phases: system preparation, jail creation, the PostgreSQL primary, the PostgreSQL standby, the two Django nodes, nginx, replication validation, and a final application check.

## Validation

- `scripts/quick-validate.sh` confirms that all five jails are running and that each service is listening on its port.
- `postgresql/validate-replication.sh` confirms that the standby is in recovery mode and that data written on the primary appears on the standby.
- `scripts/test-loadbalancer.sh` sends repeated requests and shows which node answered each one.
- Each service folder also has its own `validate.sh`.

## Security notes

- No passwords are stored in this repository. Database and administrator passwords are read from `lab.env`, and `.gitignore` excludes that file.
- The Django secret key is generated randomly during each deployment and shared by both application nodes.
- Django runs with debugging turned off, and the settings file is readable only by the application user.
- Each service runs in its own jail. The database accepts connections only from the application nodes and, for replication, from the jail network.
- Nginx accepts TLS 1.2 and 1.3. The certificate is self-signed, so it is suitable for a lab and not for production.

## Possible improvements

- Run the full deployment on a fresh FreeBSD host, start Gunicorn at boot with the supplied rc.d script, and fix the WAL archive command.
- Automatic failover. Promoting the standby is a manual step, and a Patroni-based setup is the natural next step.
- Monitoring of the jails, for example with the Prometheus and Grafana stack from my [infrastructure monitoring platform](https://github.com/developong-max/infrastructure-monitoring-platform).
- A certificate signed by a trusted authority in place of the self-signed one.

## Documentation

- [Deployment guide](docs/DEPLOYMENT.md): step-by-step deployment with replication
- [Troubleshooting](docs/TROUBLESHOOTING.md): problems met and how they were solved
