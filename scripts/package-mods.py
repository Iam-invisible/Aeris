#!/usr/bin/env python3
"""Build separate first-party mod assets and the metadata to seal inside Aeris."""
import base64
import hashlib
import json
import os
import platform
import plistlib
import subprocess
import sys
import tempfile
from pathlib import Path
from urllib.parse import urlsplit

root = Path(__file__).resolve().parent.parent
os.chdir(root)
src = Path('Packages/WispKit/Sources')
config = sys.argv[1] if len(sys.argv) > 1 else 'Debug'
if config not in ('Debug', 'Release'):
    sys.exit('Expected Debug or Release')
identity = os.getenv('WISP_SIGN_IDENTITY', '-')
url = os.getenv('WISP_MOD_BASE_URL')
if url:
    parts = urlsplit(url)
    if parts.scheme != 'https' or not parts.hostname or parts.username or parts.query or parts.fragment:
        sys.exit('WISP_MOD_BASE_URL must be an HTTPS directory')
    url = url.rstrip('/') + '/'
architectures = os.getenv('WISP_MOD_ARCHS', platform.machine()).split()
out = root / 'build' / ('mods-' + config)
out.mkdir(exist_ok=True, parents=True)
# Reuse native binaries only for identical inputs, architectures, toolchain, and identity.
# Reusing the signature also keeps installed packages valid across an unrelated app rebuild.
cache = out.parent / ('mod-stamp-' + config)
signature = hashlib.sha256(str((architectures, identity, subprocess.check_output(['swiftc','--version']))).encode())
for folder in [Path('Mods'), src / 'WebAppRuntime', src / 'Features/WebApps', src / 'Features/PageTranslation',
               src / 'Features/Passwords', src / 'BrowserCore', src / 'Shields', Path('App/WebAppRunner')]:
    for path in sorted(folder.rglob('*')):
        if path.is_file():
            signature.update(str(path).encode())
            signature.update(path.read_bytes())
signature.update(Path(__file__).read_bytes())
stamp = signature.hexdigest()
previous = json.loads(cache.read_text()) if cache.exists() else {}
cached = previous.get('stamp') == stamp
if not url:
    url = out.as_uri() + '/' if config == 'Debug' else 'https://github.com/Iam-invisible/Aeris/releases/download/v0.1.0-preview.4/'
run = subprocess.check_call
with tempfile.TemporaryDirectory(prefix='aeris-export-') as scratch:
    run(['swift', 'run', '--package-path', 'Packages/WispKit', '--scratch-path', scratch,
         'ModExporter', out])
looks = json.loads((out / 'looks.json').read_text())
(out / 'looks.json').unlink()
tools = []
for name, title, summary, icon, category, kind, tags in json.loads(Path('Mods/catalog.json').read_text()):
    tools.append(dict(id='tool.' + name, title=title, summary=summary, symbol=icon, category=category,
                      kind=kind, tags=tags.split()))


def web_app_sources(swift, tmp):
    core = src / 'BrowserCore'
    run(swift + ['-module-name', 'BrowserCore', '-emit-library', '-static', '-emit-module',
                 '-emit-module-path', tmp / 'BrowserCore.swiftmodule', '-o', tmp / 'libBrowserCore.a',
                 core / 'Brand.swift', core / 'Passwords/LoginSite.swift', core / 'Passwords/SavedLogin.swift',
                 *sorted((core / 'WebApps').glob('*.swift'))])
    flags = ['-I', tmp, '-L', tmp, '-lBrowserCore']
    (tmp / 'main.swift').write_text('WebAppRuntime.run()\n')
    run(swift + flags + [*sorted((src / 'WebAppRuntime').glob('*.swift')), tmp / 'main.swift', '-o', tmp / 'runner'])
    info = plistlib.loads(Path('App/WebAppRunner/Info.plist').read_bytes())
    info.update(CFBundleExecutable='WebAppRunner', CFBundlePackageType='APPL', CFBundleVersion='1',
                CFBundleShortVersionString='1.0', CFBundleDevelopmentRegion='en')
    encode = lambda data: base64.b64encode(data).decode('ascii')
    data = tmp / 'RunnerBytes.swift'
    data.write_text(f'let runner = "{encode((tmp / "runner").read_bytes())}"\nlet runnerInfo = "{encode(plistlib.dumps(info))}"\n')
    return flags + [data, *sorted((src / 'Features/WebApps').glob('*.swift'))]


def native(name, asset):
    with tempfile.TemporaryDirectory() as work:
        tmp = Path(work)
        slices = []
        for arch in architectures:
            swift = ['swiftc', '-swift-version', '6', '-Osize', '-target', arch + '-apple-macosx15.4']
            files = [Path('Mods/Tools', name + '.swift')]
            if name in ('assistant', 'askBar', 'quiz', 'explainSimply'):
                files = ['Mods/Tools/language.swift', '-D', dict(quiz='QUIZ', explainSimply='EXPLAIN').get(name, name.upper())]
            entry = ['Mods/Entry.swift']
            if name in ('passwords', 'shields'):
                core = src / 'BrowserCore'
                if name == 'passwords':
                    sources = [core / 'Passwords/SavedLogin.swift']
                    files += [src / 'Features/Passwords' / (unit + '.swift') for unit in ('OwnerCheck', 'PasswordVault', 'VaultKey')]
                else:
                    sources = [core / 'Shields' / (unit + '.swift') for unit in (
                        'FilterListCatalog', 'FilterListIncludes', 'FilterRuleParser', 'ScriptletIndex',
                        'ShieldsCompiledState', 'ContentBlockerListBuilder', 'ContentBlockerRule', 'GenericHidingIndex')]
                    entry = ['Mods/Shields.swift']
                    files = [src / 'Shields/ShieldsUpdater.swift']
                run(swift + ['-D', 'SHIELDS_HELPER', '-module-name', 'BrowserCore', '-emit-library', '-static',
                             '-emit-module', '-emit-module-path', tmp / 'BrowserCore.swiftmodule',
                             '-o', tmp / 'libBrowserCore.a', core / 'Brand.swift', *sources])
                files += ['-I', tmp, '-L', tmp, '-lBrowserCore']
            if name == 'translate':
                files += sorted((src / 'Features/PageTranslation').glob('*.swift'))
            if name == 'webApps':
                files += web_app_sources(swift, tmp)
            run(swift + ['-emit-library', '-module-name', 'WispTool_' + name, '-o', tmp / arch,
                         '-Xlinker', '-install_name', '-Xlinker', '@rpath/' + asset.name,
                         *entry, *files])
            slices.append(tmp / arch)
        run(['lipo', '-create', *slices, '-output', asset])
        timestamp = ['--timestamp'] if identity.startswith('Developer ID Application:') else ['--timestamp=none']
        run(['codesign', '--force', '--options', 'runtime', *timestamp, '--sign', identity, asset])


for item in tools:
    name = item['id'].split('.')[1]
    asset = out / (item['id'] + '.wispmod')
    if item['kind'] in ('native', 'rules'):
        if not cached or not asset.is_file() or hashlib.sha256(asset.read_bytes()).hexdigest() != previous.get(asset.name):
            native(name, asset)
    elif item['kind'] == 'search':
        asset.write_bytes(Path('Mods/Pages/bangs.json').read_bytes())
    else:
        if name == 'reader':
            folder = src / 'Features/Reader/Resources'
            script = '/*' + (folder / 'Readability-LICENSE.md').read_text() + '*/\n' + (folder / 'Readability.js').read_text() + '\n;' + Path('Mods/Pages/reader.js').read_text()
            undo = 'globalThis.readerPane?.remove(); globalThis.readerPane = null'
        elif name == 'darkMode':
            folder = src / 'Features/DarkMode/Resources'
            script = '/*' + (folder / 'DarkReader-LICENSE.txt').read_text() + '*/\nif (!globalThis.DarkReader) {\n' + (folder / 'darkreader.js').read_text() + '\n}\nDarkReader.setFetchMethod(window.fetch); DarkReader.enable({}); true'
            undo = 'globalThis.DarkReader?.disable()'
        else:
            script = Path('Mods/Pages', name + '.js').read_text()
            undo = dict(boosts='globalThis.stopPicking?.(); globalThis.undoList?.forEach(f=>f()); globalThis.undoList=[]',
                        lectureMode='globalThis.lecture?.remove(); globalThis.lecture=null').get(name, '')
        asset.write_text(json.dumps(dict(script=script, undo=undo)))

cache.write_text(json.dumps(dict(stamp=stamp, **{a.name:hashlib.sha256(a.read_bytes()).hexdigest() for a in out.glob('*.wispmod')})))
items = tools + looks
for item in items:
    data = (out / (item['id'] + '.wispmod')).read_bytes()
    item.update(bytes=len(data), sha256=hashlib.sha256(data).hexdigest())
feed = root / 'build' / 'StockCatalog.json'
feed.write_text(json.dumps(dict(items=items, source=url), ensure_ascii=False, separators=(',', ':')))
print(f'{len(items)} packages in {out}, {feed.stat().st_size} bytes of metadata')
