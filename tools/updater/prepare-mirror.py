#!/usr/bin/env python3
"""Prepare a versioned, immutable mirror from published GitHub release files."""
import hashlib
import json
import shutil
import sys
from pathlib import Path
from urllib.parse import urlsplit

if len(sys.argv) != 4:
    raise SystemExit('Usage: prepare-mirror.py RELEASE_DIR MIRROR_DIR HTTPS_BASE_URL')
release, mirror, base = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3].rstrip('/')
if urlsplit(base).scheme != 'https' or not urlsplit(base).hostname:
    raise SystemExit('HTTPS base URL required')
data = json.loads((release / 'crm-update.json').read_text(encoding='utf-8'))
build = data['build']
if not isinstance(build, int) or build < 1:
    raise SystemExit('Invalid build')
dest = mirror / 'versions' / str(build)
if dest.exists():
    raise SystemExit('Build already exists; refusing to overwrite')
dest.mkdir(parents=True)
for platform, filename in [('windows', 'CRM-windows.zip'), ('macos', 'CRM-macos.zip')]:
    src = release / filename
    hasher = hashlib.sha256()
    with src.open('rb') as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b''):
            hasher.update(chunk)
    digest = hasher.hexdigest()
    if digest != data['packages'][platform]['sha256']:
        raise SystemExit(f'Hash mismatch for {filename}')
    shutil.copyfile(src, dest / filename)
    data['packages'][platform]['url'] = f'{base}/updates/versions/{build}/{filename}'
(dest / 'crm-update.json').write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding='utf-8')
latest = mirror / 'latest'
latest.mkdir(exist_ok=True)
tmp = latest / 'crm-update.json.tmp'
tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding='utf-8')
tmp.replace(latest / 'crm-update.json')
print(f'Prepared build {build} in {mirror}')
