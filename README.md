# seatsnap-deploy

Desired state of the SeatSnap environments. Portainer stacks watch this repo (single branch: `master`).

| Path | Portainer stack | Frontend port on host | Caddy subdomain |
|---|---|---|---|
| `envs/staging/docker-compose.yml` | `seatsnap-staging` | `127.0.0.1:18081` | `staging.seatsnap.<DOMAIN>` |
| `envs/prod/docker-compose.yml` | `seatsnap-prod` | `127.0.0.1:18080` | `seatsnap.<DOMAIN>` |

This repo is static: CI in the app repo never writes to it. Images use moving tags (`:staging`, `:prod`); the app repo's workflows re-point the tag and then call the stack's **Portainer webhook** to redeploy. Enable **Re-pull image** on each stack, or Portainer keeps the old image. `APP_VERSION` and `GIT_SHA` are baked into the images at build time. Secrets live in
Portainer's stack environment (see `.env.example`), never here.

**Rollback:** the compose files do not pin versions, so `git revert` does not roll back the images. Re-point the moving tag at an older version instead: follow the [rollback runbook](https://github.com/SeatSnap/seat-snap/blob/dev/docs/runbooks/rollback.md). Every build also keeps an immutable `sha-<sha7>` tag, and releases keep `vX.Y.Z`.

**Restart:** `scripts/restart-env.sh [observability|staging|prod ...]` restarts the stacks in dependency order and waits until they are healthy (default: all three).

**Branch rules** of the app repo are code: see [iac/github](iac/github/README.md).

**One-time on the server:** `docker network create observability-staging && docker network create observability-prod`. Each app stack joins only its own network and Alloy joins both, so staging and prod cannot reach each other.

## Observability (`observability/`)
Prometheus, Alertmanager, Loki, Tempo, Grafana and Alloy. It is **not** a Portainer stack: it bind-mounts
config files, which Portainer CE git stacks cannot do. Run it on the host:

```sh
git clone https://github.com/SeatSnap/deploy /opt/seatsnap-deploy
cp /opt/seatsnap-deploy/observability/.env.example /opt/seatsnap-deploy/observability/.env   # set GRAFANA_ADMIN_PASSWORD
/opt/seatsnap-deploy/scripts/deploy-observability.sh
```
Cron (every 5 minutes): `*/5 * * * * /opt/seatsnap-deploy/scripts/deploy-observability.sh >> /var/log/deploy-observability.log 2>&1`

Grafana listens on `127.0.0.1:13000` (Caddy publishes it at `grafana.seatsnap.<DOMAIN>`). Anonymous access is off; create
accounts for the team and the teacher under Administration -> Users. Apps send OTLP to `http://alloy:4318`; browsers send
Faro telemetry to `/collect` on their own origin.

## Backing services and backups
- **Postgres:** `scripts/backup-postgres.sh` dumps both stacks nightly to `/opt/backups/<env>/` (7 days kept). Cron:
  `30 2 * * * /opt/seatsnap-deploy/scripts/backup-postgres.sh >> /var/log/backup-postgres.log 2>&1`.
  Restore: `gunzip -c FILE.sql.gz | docker exec -i <postgres-container> psql -U postgres`.
- **OpenSearch:** security plugin enabled. Set `OPENSEARCH_ADMIN_PASSWORD` in each Portainer stack (strong password, or the
  container will not start). Needs `sysctl -w vm.max_map_count=262144` on the host.
- **Valkey:** persists to a volume (AOF). Eviction is `volatile-lru`, so only keys with a TTL (such as seat holds) can be evicted.
- **Variable names** match the local stack: `KAFKA_BOOTSTRAP`, `REDIS_URL`, `OPENSEARCH_URL`, `DATABASE_URL`.
