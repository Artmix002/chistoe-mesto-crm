#!/usr/bin/env bash
# Restores a backup into a throwaway PostgreSQL container and checks that the
# expected CRM tables and core row counts are readable. Never touches the
# production database or its volume.
set -euo pipefail
script_dir=$(cd "$(dirname "$0")" && pwd)
python3 -c 'from PIL import Image'

backup=${1:?usage: verify_backup.sh /path/to/crm-YYYYmmdd-HHMMSS.sql.gz}
test -s "$backup"
gzip -t "$backup"
stamp=$(basename "$backup" .sql.gz)
stamp=${stamp#crm-}
backup_dir=$(cd "$(dirname "$backup")" && pwd)
manifest="$backup_dir/checksums-$stamp.sha256"
test -s "$manifest"
(
  cd "$backup_dir"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum -c "$manifest"
  else
    shasum -a 256 -c "$manifest"
  fi
)

name=""
cleanup() {
  if [ -n "$name" ]; then docker rm -f "$name" >/dev/null 2>&1 || true; fi
}
trap cleanup EXIT

name=$(docker run -d \
  -e POSTGRES_DB=crm -e POSTGRES_USER=crm -e POSTGRES_PASSWORD=verify \
  postgres:16-alpine)

ready=0
for _ in $(seq 1 60); do
  if docker exec "$name" pg_isready -h 127.0.0.1 -U crm -d crm >/dev/null 2>&1; then
    ready=1
    break
  fi
  sleep 1
done
if [ "$ready" -ne 1 ]; then
  echo "Verification failed: temporary database did not become ready" >&2
  docker logs "$name" >&2 || true
  exit 1
fi

# ON_ERROR_STOP aborts the restore on the first SQL error instead of silently
# producing an incomplete database.
gunzip -c "$backup" | docker exec -i "$name" \
  psql -v ON_ERROR_STOP=1 -U crm -d crm -q >/dev/null

for table in crm_users crm_sessions crm_changes crm_snapshots crm_revisions crm_configuration; do
  present=$(docker exec "$name" psql -U crm -d crm -Atc \
    "select to_regclass('public.$table') is not null")
  if [ "$present" != "t" ]; then
    echo "Verification failed: table $table is missing" >&2
    exit 1
  fi
done

count() {
  docker exec "$name" psql -U crm -d crm -Atc "select count(*) from $1"
}
snapshots=$(count crm_snapshots)
changes=$(count crm_changes)
users=$(count crm_users)

if [ "$users" -lt 1 ]; then
  echo "Verification failed: no CRM users in the restored backup" >&2
  exit 1
fi

for directory in media content-media; do
  archive="$(dirname "$backup")/$directory-$stamp.tar.gz"
  if [ ! -s "$archive" ]; then
    echo "Verification failed: missing media archive $archive" >&2
    exit 1
  fi
  gzip -t "$archive"
  tar tzf "$archive" >/dev/null
  # Decode photos from the restored archive without extracting untrusted paths.
  python3 "$script_dir/verify_media_archive.py" "$archive"
done

echo "Backup verification passed: snapshots=$snapshots changes=$changes users=$users"
