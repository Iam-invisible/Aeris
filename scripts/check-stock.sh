#!/usr/bin/env bash
# Fail packaging if old resources or the built-in catalog slip back into the app.
set -euo pipefail
APP="${1:?Path to Aeris.app}"
ASSETS="${2:?Path to the corresponding mod files}"
python3 -I - "$APP" "$ASSETS" <<'PY'
import hashlib, json, plistlib, sys
from pathlib import Path
app, assets = map(Path, sys.argv[1:])
contents = app / 'Contents'
info = plistlib.loads((contents / 'Info.plist').read_bytes())
for key in ('CFBundleName', 'CFBundleDisplayName', 'CFBundleExecutable'):
    assert info[key] == 'Aeris', key
assert info['CFBundleIdentifier'] == 'com.wisp.browser'
assert (contents / 'MacOS' / info['CFBundleExecutable']).is_file()
catalog = contents / 'Resources/StockCatalog.json'
items = json.loads(catalog.read_bytes())['items']
assert all('Wisp' not in i['title'] + i['summary'] for i in items), 'Stale mod branding'
for file in contents.rglob('*'):
    if file.name in {'AfterSetup.zip','Meadow.mp4','WebAppRunner.app','WispKit_DarkMode.bundle',
                     'WispKit_Reader.bundle','WispKit_Shell.bundle'} or file.suffix == '.wispmod':
        sys.exit(f'Unexpected bundled payload {file}')
for file in (contents / 'MacOS').glob('*'):
    data = file.read_bytes()
    for marker in (b'ModSynth', b'ytd-thumbnail img', b'.mw-parser-output',
                   b'WISPPW1', b'WispWebAppURL', b'ShieldsUpdater', b'PageTranslationModel'):
        if marker in data:
            sys.exit(f'Unexpected {marker} in {file}')
ids = {item['id'] for item in items}
assert len(items) == len(ids) and {'tool.shields', 'tool.passwords', 'tool.spaces'} <= ids
for item in items:
    payload = (assets / (item['id'] + '.wispmod')).read_bytes()
    assert len(payload) == item['bytes'] and hashlib.sha256(payload).hexdigest() == item['sha256'], item['id']
print(f"Verified {len(items)} external mods, {sum(i['bytes'] for i in items)} bytes. Catalog {catalog.stat().st_size} bytes.")
PY
