#!/bin/bash
# Runs once, as root, at first boot. The application itself arrives with the deploy workflow.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y docker.io docker-compose-v2 amazon-ecr-credential-helper
