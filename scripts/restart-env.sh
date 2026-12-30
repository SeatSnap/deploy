#!/bin/bash
# Restart (or wake) the stacks on the server in dependency order. Data is kept.
# Usage: restart-env.sh [observability|staging|prod ...]   (default: all three)
#
# Works on the existing containers, so the secrets stay in Portainer. To pull new images or apply a changed compose
# file, redeploy the stack in Portainer instead.
set -euo pipefail
cd "$(dirname "$0")/.."

TIMEOUT="${TIMEOUT:-240}"   # seconds each step may take to become healthy

# Prints the container ids of the given services, also when they are stopped.
containers() {
  local project=$1 service
  shift
  for service in "$@"; do
    docker ps -aq --filter "label=com.docker.compose.project=$project" \
                  --filter "label=com.docker.compose.service=$service"
  done
}

restart_step() {
  local project=$1 ids id status deadline
  shift
  mapfile -t ids < <(containers "$project" "$@")
  if [ ${#ids[@]} -ne $# ]; then
    echo "$project: expected $# containers for: $*, found ${#ids[@]}. Redeploy the stack in Portainer." >&2
    return 1
  fi
  echo "$project: restarting $*"
  docker restart "${ids[@]}" >/dev/null

  deadline=$((SECONDS + TIMEOUT))
  for id in "${ids[@]}"; do
    until status=$(docker inspect -f '{{.State.Health.Status}}' "$id") && [ "$status" = healthy ]; do
      if [ "$SECONDS" -ge "$deadline" ]; then
        echo "$project: $(docker inspect -f '{{.Name}}' "$id") is $status after ${TIMEOUT}s" >&2
        return 1
      fi
      sleep 2
    done
  done
}

restart_app() {
  local project="seatsnap-$1"
  restart_step "$project" postgres redpanda valkey opensearch
  restart_step "$project" events inventory booking payments tickets
  restart_step "$project" gateway
  restart_step "$project" frontend   # last: NGINX looks up the gateway's address only when it starts
}

restart_observability() {
  echo "observability: restarting"
  for net in observability-staging observability-prod; do
    docker network inspect "$net" >/dev/null 2>&1 || docker network create "$net"
  done
  docker compose -f observability/docker-compose.yml up -d --force-recreate
}

[ $# -gt 0 ] || set -- observability staging prod
for target in "$@"; do
  case $target in
    observability | staging | prod) ;;
    *) echo "unknown environment: $target (use observability, staging or prod)" >&2; exit 2 ;;
  esac
done

for target in "$@"; do
  if [ "$target" = observability ]; then restart_observability; else restart_app "$target"; fi
done
echo "done: $* in $((SECONDS / 60)) min $((SECONDS % 60)) s"
