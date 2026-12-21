# seatsnap-deploy

Desired state of the SeatSnap environments. Portainer stacks watch this repo (single branch: `main`).

| Path | Portainer stack | Frontend port on host | Caddy subdomain |
|---|---|---|---|
| `envs/staging/docker-compose.yml` | `seatsnap-staging` | `127.0.0.1:18081` | `staging.seatsnap.<DOMAIN>` |
| `envs/prod/docker-compose.yml` | `seatsnap-prod` | `127.0.0.1:18080` | `seatsnap.<DOMAIN>` |

This repo is static: CI in the app repo never writes to it. Images use moving tags (`:staging`, `:prod`); the app repo's workflows re-point the tag and then call the stack's **Portainer webhook** to redeploy. Enable **Re-pull image** on each stack, or Portainer keeps the old image. `APP_VERSION` and `GIT_SHA` are baked into the images at build time. Secrets live in
Portainer's stack environment (see `.env.example`), never here.

**Rollback:** the compose files no longer pin versions, so `git revert` does not roll back the image. Re-point the moving tag at an older image instead, e.g. `crane tag ghcr.io/<owner>/seatsnap-booking:v0.1.0 prod` for each image, then redeploy the stack in Portainer. Every build also keeps an immutable `sha-<sha7>` tag, and releases keep `vX.Y.Z`.

**One-time on the server:** `docker network create observability`

## Observability (`observability/`)
Prometheus, Alertmanager, Loki, Tempo, Grafana and Alloy. It is **not** a Portainer stack: it bind-mounts
config files, which Portainer CE git stacks cannot do. Run it on the host:

```sh
git clone https://github.com/SeatSnap/deploy /opt/seatsnap-deploy
docker network create observability
cp /opt/seatsnap-deploy/observability/.env.example /opt/seatsnap-deploy/observability/.env   # set GRAFANA_ADMIN_PASSWORD
/opt/seatsnap-deploy/scripts/deploy-observability.sh
```
Cron (every 5 minutes): `*/5 * * * * /opt/seatsnap-deploy/scripts/deploy-observability.sh >> /var/log/deploy-observability.log 2>&1`

Grafana listens on `127.0.0.1:13000` (Caddy publishes it at `grafana.seatsnap.<DOMAIN>`). Anonymous access is off; create
accounts for the team and the teacher under Administration -> Users. Apps send OTLP to `http://alloy:4318`; browsers send
Faro telemetry to `/collect` on their own origin.
