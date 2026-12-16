#!/usr/bin/env bash
# Initial deployment on a fresh Ubuntu server.
# Usage: CRM_OWNER_PIN=1234 ./install.sh crm.example.com
set -euo pipefail
cd "$(dirname "$0")"

domain=${1:-}
if [ -z "$domain" ]; then
  echo "usage: CRM_OWNER_PIN=1234 $0 crm.example.com" >&2
  exit 1
fi

if [ ! -f .env ]; then
  pin=${CRM_OWNER_PIN:-}
  if ! [[ "$pin" =~ ^[0-9]{4}$ ]] || [ "$pin" = "0000" ]; then
    echo 'Set CRM_OWNER_PIN to four digits (not 0000) before the first install' >&2
    exit 1
  fi
  umask 077
  db_password=$(openssl rand -base64 48 | tr -d '/+=' | head -c 40)
  cat >.env <<EOF
POSTGRES_PASSWORD=$db_password
CRM_OWNER_PIN=$pin
CRM_OWNER_NAME=${CRM_OWNER_NAME:-Владелец}
CRM_DOMAIN=$domain
EOF
  echo 'Created .env with a random database password'
else
  echo 'Using the existing .env; database password and PIN are preserved'
fi

DC="docker compose"
docker compose version >/dev/null 2>&1 || DC="docker-compose"
./preflight.sh
$DC up -d --build

for _ in $(seq 1 30); do
  if curl -fsS http://127.0.0.1:8080/ >/dev/null 2>&1; then
    break
  fi
  sleep 1
done

if ! curl -fsS http://127.0.0.1:8080/ >/dev/null 2>&1; then
  echo 'API did not start; recent logs:' >&2
  $DC logs --tail=50 api >&2 || true
  exit 1
fi

echo "CRM API is running. Open https://$domain/ in the app."
echo "Backups: ./backup.sh && ./verify_backup.sh backups/<file>"
