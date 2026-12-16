#!/usr/bin/env bash
# Creates a consistent logical backup of the CRM database.
# Run from backend/vps_api (where docker-compose.yml lives).
set -euo pipefail
cd "$(dirname "$0")"

BACKUP_DIR=${BACKUP_DIR:-./backups}
RETENTION_DAYS=${RETENTION_DAYS:-14}
DC="docker compose"
docker compose version >/dev/null 2>&1 || DC="docker-compose"
umask 077
mkdir -p "$BACKUP_DIR"

stamp=$(date -u +%Y%m%d-%H%M%S)
file="$BACKUP_DIR/crm-$stamp.sql.gz"
tmp="$file.tmp"
cleanup() { rm -f "$tmp"; }
trap cleanup EXIT

# The official PostgreSQL image trusts local socket connections, so no
# password is placed on the command line or in the environment.
$DC exec -T db sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" --no-owner --no-privileges' | gzip -9 >"$tmp"

gzip -t "$tmp"
size=$(wc -c <"$tmp" | tr -d ' ')
if [ "$size" -lt 100 ]; then
  echo "Backup failed: dump is suspiciously small ($size bytes)" >&2
  exit 1
fi

for directory in media content-media; do
  archive="$BACKUP_DIR/$directory-$stamp.tar.gz"
  $DC exec -T api tar czf - -C "/data/$directory" . >"$archive.tmp"
  gzip -t "$archive.tmp"
  mv "$archive.tmp" "$archive"
done

mv "$tmp" "$file"
(
  cd "$BACKUP_DIR"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "crm-$stamp.sql.gz" "media-$stamp.tar.gz" "content-media-$stamp.tar.gz"
  else
    shasum -a 256 "crm-$stamp.sql.gz" "media-$stamp.tar.gz" "content-media-$stamp.tar.gz"
  fi
) >"$BACKUP_DIR/checksums-$stamp.sha256.tmp"
mv "$BACKUP_DIR/checksums-$stamp.sha256.tmp" "$BACKUP_DIR/checksums-$stamp.sha256"
echo "Backup created: $file ($size bytes)"

# Retention only removes local dumps; keep an encrypted off-site copy as well.
find "$BACKUP_DIR" -type f \( -name 'crm-*.sql.gz' -o -name 'media-*.tar.gz' -o -name 'content-media-*.tar.gz' -o -name 'checksums-*.sha256' \) -mtime +"$RETENTION_DAYS" -print -delete
