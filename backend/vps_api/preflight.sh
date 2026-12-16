#!/usr/bin/env bash
# Checks the VPS before the first start. Read-only: does not start services.
set -euo pipefail
cd "$(dirname "$0")"

errors=0
warnings=0
error() { echo "ERROR: $*" >&2; errors=$((errors + 1)); }
warn() { echo "WARN: $*" >&2; warnings=$((warnings + 1)); }

command -v docker >/dev/null 2>&1 || error 'Docker не установлен'
DC='docker compose'
if command -v docker >/dev/null 2>&1 && ! docker compose version >/dev/null 2>&1; then
  if command -v docker-compose >/dev/null 2>&1; then
    DC='docker-compose'
  else
    error 'Нет docker compose'
  fi
fi

if [ ! -f .env ]; then
  error 'Нет файла .env (скопируйте .env.example и заполните значения)'
else
  set -a
  # shellcheck disable=SC1091
  . ./.env
  set +a
  if [ -z "${POSTGRES_PASSWORD:-}" ] || [[ "${POSTGRES_PASSWORD}" == change-* ]] || [ "${#POSTGRES_PASSWORD}" -lt 16 ]; then
    error 'POSTGRES_PASSWORD пуст, является примером или короче 16 символов'
  fi
  if ! [[ "${CRM_OWNER_PIN:-}" =~ ^[0-9]{4}$ ]]; then
    error 'CRM_OWNER_PIN должен состоять ровно из 4 цифр'
  elif [ "${CRM_OWNER_PIN}" = '0000' ]; then
    error 'CRM_OWNER_PIN не должен быть 0000'
  fi
  if [ -z "${CRM_DOMAIN:-}" ] || [[ "${CRM_DOMAIN}" == change-* ]]; then
    error 'CRM_DOMAIN не задан'
  fi
fi

if [ -f .env ]; then
  $DC config >/dev/null 2>&1 || error '$DC config завершился с ошибкой'
fi

if [ -n "${CRM_DOMAIN:-}" ] && [[ "${CRM_DOMAIN}" != change-* ]]; then
  resolved=$(getent hosts "$CRM_DOMAIN" 2>/dev/null | awk 'NR==1 {print $1}')
  public_ip=$(curl -fsS --max-time 5 https://api.ipify.org 2>/dev/null || true)
  if [ -z "$resolved" ]; then
    warn "DNS для $CRM_DOMAIN пока не находится; Caddy не выпустит сертификат"
  elif [ -n "$public_ip" ] && [ "$resolved" != "$public_ip" ]; then
    warn "DNS $CRM_DOMAIN указывает на $resolved, а публичный IP сервера — $public_ip"
  fi
fi

available_kb=$(df -Pk . | awk 'NR==2 {print $4}')
if [ "${available_kb:-0}" -lt 2097152 ]; then
  warn 'Свободно меньше 2 ГБ: образы, база и резервные копии могут не поместиться'
fi

for port in 80 443; do
  if command -v ss >/dev/null 2>&1 && ss -ltn 2>/dev/null | awk '{print $4}' | grep -Eq "[:.]${port}$"; then
    warn "Порт $port уже занят (возможно, это прошлый запуск Caddy)"
  fi
done

if [ "$errors" -gt 0 ]; then
  echo "Проверка не пройдена: ошибок $errors, предупреждений $warnings" >&2
  exit 1
fi
echo "Проверка пройдена: предупреждений $warnings. Можно запускать docker compose up -d --build"
