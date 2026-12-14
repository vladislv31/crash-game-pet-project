#!/bin/bash
# Runs on an EC2 server as root, sent by .github/workflows/deploy.yml through SSM.
# Expects ROLE (app, load or monitoring), REGISTRY, IMAGE_TAG (the commit hash), REPOSITORY (owner/name on GitHub),
# GAME_SERVER_ADDR, LOAD_GENERATOR_ADDR and GRAFANA_ADDR (private host:port of the servers), SNS_TOPIC_ARN.
set -euo pipefail

# SSM starts commands without HOME; docker and the ECR credential helper need it.
export HOME=/root

# On a fresh server the first-boot script may still be installing Docker.
cloud-init status --wait >/dev/null || true

mkdir -p /opt/crash-game "$HOME/.docker"
cd /opt/crash-game

echo "{\"credHelpers\":{\"$REGISTRY\":\"ecr-login\"}}" >"$HOME/.docker/config.json"

# The compose files and ops/ (Prometheus and Grafana configs) of the deployed commit; ops/ is replaced as a whole.
rm -rf ops
curl -fsSL "https://codeload.github.com/$REPOSITORY/tar.gz/$IMAGE_TAG" |
  tar -xz --strip-components=1 --wildcards '*/docker-compose.yml' '*/docker-compose.deploy.yml' '*/ops/*'

compose() {
  docker compose -f docker-compose.yml -f docker-compose.deploy.yml --profile app --profile observability "$@"
}

case "$ROLE" in
  app)
    compose pull --quiet game-server web
    # web brings up game-server, PostgreSQL and Redis through depends_on.
    compose up -d --no-build --wait --wait-timeout 180 web
    # Left over from deploys made before the load generator had a server of its own.
    compose rm -sf load-generator
    ;;
  load)
    compose pull --quiet load-generator
    compose up -d --no-build --no-deps --wait --wait-timeout 180 load-generator
    ;;
  monitoring)
    compose pull --quiet prometheus grafana
    # Provisioning files are read only at start, so a changed alert rule needs a fresh container.
    compose up -d --no-build --wait --wait-timeout 180 --force-recreate prometheus grafana
    ;;
  *)
    echo "Unknown ROLE: $ROLE" >&2
    exit 1
    ;;
esac

# Old images would fill the 16 GB disk after enough deploys.
docker image prune -af >/dev/null
compose ps --format 'table {{.Service}}\t{{.Status}}'
