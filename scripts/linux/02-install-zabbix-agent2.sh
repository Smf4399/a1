#!/usr/bin/env bash
# Install Zabbix Agent 2 (7.0) on Ubuntu and point it at the lab Zabbix server.
# Usage: sudo bash 02-install-zabbix-agent2.sh [SERVER_IP] [HOSTNAME]
# Defaults: SERVER_IP=192.168.10.30, HOSTNAME=short hostname

set -euo pipefail

if [[ ${EUID} -ne 0 ]]; then
  echo "Run this script with sudo or as root." >&2
  exit 1
fi

SERVER_IP="${1:-192.168.10.30}"
AGENT_HOSTNAME="${2:-$(hostname -s)}"
CONF="/etc/zabbix/zabbix_agent2.conf"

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

echo "[1/4] Installing Zabbix 7.0 repository for Ubuntu ${VERSION_ID} ..."
apt-get update
apt-get install -y wget
RELEASE_DEB="/tmp/zabbix-release_7.0.deb"
wget -q -O "${RELEASE_DEB}" \
  "https://repo.zabbix.com/zabbix/7.0/ubuntu/pool/main/z/zabbix-release/zabbix-release_latest_7.0+ubuntu${VERSION_ID}_all.deb"
dpkg -i "${RELEASE_DEB}"

echo "[2/4] Installing zabbix-agent2 ..."
apt-get update
apt-get install -y zabbix-agent2

echo "[3/4] Configuring agent (Server=${SERVER_IP}, Hostname=${AGENT_HOSTNAME}) ..."
set_config() {
  local key="$1"
  local value="$2"
  if grep -qE "^#?${key}=" "${CONF}"; then
    sed -i -E "s|^#?${key}=.*|${key}=${value}|" "${CONF}"
  else
    echo "${key}=${value}" >> "${CONF}"
  fi
}

set_config "Server" "${SERVER_IP}"
set_config "ServerActive" "${SERVER_IP}"
set_config "Hostname" "${AGENT_HOSTNAME}"

echo "[4/4] Starting and enabling zabbix-agent2 ..."
systemctl enable --now zabbix-agent2
systemctl restart zabbix-agent2
systemctl --no-pager --full status zabbix-agent2 | head -n 15 || true

# Open the agent port only if a local firewall is active.
if command -v ufw >/dev/null 2>&1 && ufw status 2>/dev/null | grep -q "Status: active"; then
  ufw allow from "${SERVER_IP}" to any port 10050 proto tcp >/dev/null
  echo "UFW: allowed TCP/10050 from ${SERVER_IP}."
fi

echo
echo "Zabbix Agent 2 installed. Hostname=${AGENT_HOSTNAME}, Server=${SERVER_IP}."
echo "Make sure a host with this name and an Agent interface on port 10050 exists in Zabbix."
