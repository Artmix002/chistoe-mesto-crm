#!/bin/bash
set -eu
pid="$1"
archive="$2"
app="$3"
work="$4"
log="$work/update.log"
exec >>"$log" 2>&1
trap '[ ! -e "$app" ] || /usr/bin/open -a "$app" || true' ERR
stage="$work/stage"
backup="${app}.crm-previous"
mkdir -p "$stage"
/usr/bin/ditto -x -k "$archive" "$stage"
source_app="$stage/Чистое место CRM.app"
test -x "$source_app/Contents/MacOS/Чистое место CRM"
# Check writability before the running application is closed.
test -w "$(dirname "$app")"
printf ready > "$work/ready"
while kill -0 "$pid" 2>/dev/null; do sleep 1; done
if [ -e "$backup" ]; then rm -rf "$backup"; fi
mv "$app" "$backup"
if ! /usr/bin/ditto "$source_app" "$app" || ! /usr/bin/open -a "$app"; then
  rm -rf "$app"
  mv "$backup" "$app"
  /usr/bin/open -a "$app" || true
  exit 1
fi
