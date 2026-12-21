#!/bin/bash
# Nightly Postgres backup for the staging and prod stacks (pg_dumpall, gzip, 7-day retention).
# Cron:  30 2 * * * /opt/seatsnap-deploy/scripts/backup-postgres.sh >> /var/log/backup-postgres.log 2>&1
# Usage: backup-postgres.sh [staging|prod ...]   (default: both)
# Restore: gunzip -c FILE.sql.gz | docker exec -i <postgres-container> psql -U postgres
set -euo pipefail

BACKUP_DIR="${BACKUP_DIR:-/opt/backups}"
KEEP_DAYS="${KEEP_DAYS:-7}"
envs=("$@")
[ ${#envs[@]} -gt 0 ] || envs=(staging prod)

status=0
for env in "${envs[@]}"; do
  # Portainer names the compose project after the stack, e.g. seatsnap-prod.
  container=$(docker ps -q \
    --filter "label=com.docker.compose.project=seatsnap-$env" \
    --filter "label=com.docker.compose.service=postgres")
  if [ -z "$container" ]; then
    echo "$(date -u +%FT%TZ) $env: postgres container not found" >&2
    status=1
    continue
  fi
  dir="$BACKUP_DIR/$env"
  mkdir -p "$dir"
  file="$dir/pg-$env-$(date -u +%Y%m%d-%H%M).sql.gz"
  # Write to a temp file first so a failed dump never leaves a half-written backup.
  if docker exec "$container" pg_dumpall -U postgres | gzip > "$file.tmp"; then
    mv "$file.tmp" "$file"
    echo "$(date -u +%FT%TZ) $env: wrote $file ($(du -h "$file" | cut -f1))"
  else
    rm -f "$file.tmp"
    echo "$(date -u +%FT%TZ) $env: backup FAILED" >&2
    status=1
  fi
  find "$dir" -name 'pg-*.sql.gz' -mtime +"$KEEP_DAYS" -delete
done
exit $status
