#!/usr/bin/env bash
# Install Docker Engine and the Docker Compose plugin on Ubuntu Server.
# Usage: sudo bash 01-install-docker.sh

set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
  echo "Run this script with sudo or as root." >&2
  exit 1
fi

if [[ ! -r /etc/os-release ]]; then
  echo "/etc/os-release not found. This script is for Ubuntu." >&2
  exit 1
fi

# shellcheck disable=SC1091
. /etc/os-release
if [[ ${ID:-} != "ubuntu" ]]; then
  echo "This script is for Ubuntu (detected: ${ID:-unknown})." >&2
  exit 1
fi

echo "[1/4] Installing prerequisites ..."
apt-get update
apt-get install -y ca-certificates curl gnupg

echo "[2/4] Adding Docker official repository ..."
install -m 0755 -d /etc/apt/keyrings
if [[ ! -f /etc/apt/keyrings/docker.asc ]]; then
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
fi
chmod a+r /etc/apt/keyrings/docker.asc

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" \
  > /etc/apt/sources.list.d/docker.list

echo "[3/4] Installing Docker Engine, CLI, containerd and Compose plugin ..."
apt-get update
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

echo "[4/4] Enabling Docker service ..."
systemctl enable --now docker

if [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
  usermod -aG docker "${SUDO_USER}"
  echo "Added ${SUDO_USER} to the docker group. Log out and back in to use docker without sudo."
fi

echo
docker --version
docker compose version
echo "Docker installation complete."
