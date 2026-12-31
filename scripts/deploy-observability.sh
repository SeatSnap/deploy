#!/bin/sh
# Pull the latest config and (re)start the observability stack. Run from cron every 5 minutes:
#   */5 * * * * /opt/seatsnap-deploy/scripts/deploy-observability.sh >> /var/log/deploy-observability.log 2>&1
# Needs observability/.env (see observability/.env.example).
set -eu
cd "$(dirname "$0")/.."

before=$(git rev-parse HEAD)
git pull --ff-only
after=$(git rev-parse HEAD)

for net in observability-staging observability-prod; do
  docker network inspect "$net" >/dev/null 2>&1 || docker network create "$net"
done
docker compose -f observability/docker-compose.yml up -d

# Config files are bind-mounted, so compose does not notice edits: restart if observability/ changed.
if [ "$before" != "$after" ] && ! git diff --quiet "$before" "$after" -- observability; then
  echo "observability config changed: restarting"
  docker compose -f observability/docker-compose.yml restart
fi
