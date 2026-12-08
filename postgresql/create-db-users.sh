#!/bin/sh
# Creates the application database and the two database users.
# Run inside the pgprimary jail after PostgreSQL has started.
# Required environment variables: INFRA_DB_PASSWORD, REPLICATOR_PASSWORD

: "${INFRA_DB_PASSWORD:?Set INFRA_DB_PASSWORD before running}"
: "${REPLICATOR_PASSWORD:?Set REPLICATOR_PASSWORD before running}"

su - postgres -c "psql -c \"CREATE USER infra_user WITH PASSWORD '$INFRA_DB_PASSWORD';\" 2>/dev/null || echo 'infra_user may already exist'"
su - postgres -c "psql -c \"CREATE DATABASE infra_tester OWNER infra_user;\" 2>/dev/null || echo 'Database may already exist'"
su - postgres -c "psql -c \"GRANT ALL PRIVILEGES ON DATABASE infra_tester TO infra_user;\""
su - postgres -c "psql -c \"CREATE USER replicator WITH REPLICATION PASSWORD '$REPLICATOR_PASSWORD';\" 2>/dev/null || echo 'replicator may already exist'"
