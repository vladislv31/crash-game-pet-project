#!/bin/bash
# Runs on the EC2 server as root, sent by .github/workflows/deploy.yml through SSM.
# Expects REGISTRY, IMAGE_TAG (the commit hash) and REPOSITORY (owner/name on GitHub).
set -euo pipefail

# SSM starts commands without HOME; docker and the ECR credential helper need it.
export HOME=/root

# On a fresh server the first-boot script may still be installing Docker.
cloud-init status --wait >/dev/null || true

mkdir -p /opt/crash-game "$HOME/.docker"
cd /opt/crash-game

echo "{\"credHelpers\":{\"$REGISTRY\":\"ecr-login\"}}" >"$HOME/.docker/config.json"

for file in docker-compose.yml docker-compose.deploy.yml; do
  curl -fsSL "https://raw.githubusercontent.com/$REPOSITORY/$IMAGE_TAG/$file" -o "$file"
done

compose() {
  docker compose -f docker-compose.yml -f docker-compose.deploy.yml --profile app "$@"
}

compose pull --quiet
compose up -d --no-build --wait --wait-timeout 180
# Old images would fill the 16 GB disk after enough deploys.
docker image prune -af >/dev/null
compose ps --format 'table {{.Service}}\t{{.Status}}'
