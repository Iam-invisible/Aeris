#!/usr/bin/env bash
# Exercise the real packaging and exit traps without launching the user's browser.
set -euo pipefail
cd "$(dirname "$0")/.."
fixture="$(mktemp -d -t aeris-cleanup-test)"
trap 'rm -rf "$fixture"' EXIT
mkdir -p "$fixture"/{scripts,bin,tmp,Packages/WispKit,build/backups,build/release}
cp scripts/{build.sh,run.sh,test.sh,save-release.py,unregister-temp.sh} "$fixture/scripts"
cd "$fixture"
export TMPDIR="$fixture/tmp" PATH="$fixture/bin:$PATH" WISP_SIGN_IDENTITY=-
echo keep > build/backups/profile
echo keep > build/renderer.cpp
for stub in scripts/{bootstrap.sh,package-mods.py,check-stock.sh}; do
  printf '#!/bin/bash\nexit 0\n' > "$stub"
done
cat > bin/xcodebuild <<'STUB'
#!/bin/bash
set -eu
while [[ "$1" != -derivedDataPath ]]; do shift; done
app="$2/Build/Products/Debug/Aeris.app"
mkdir -p "$app/Contents/MacOS"
printf '#!/bin/bash\necho "$0" > launched\n' > "$app/Contents/MacOS/Aeris"
chmod +x "$app/Contents/MacOS/Aeris"
echo "$VERSION" > "$app/Contents/version"
exit "${FAIL:-0}"
STUB
cat > bin/swift <<'STUB'
#!/bin/bash
set -eu
[[ "$1" == test && "$2" == --scratch-path && "$4" == --parallel ]] || exit 2
touch "$3/test-output"
exit "${FAIL:-0}"
STUB
printf '#!/bin/bash\nexit 1\n' > bin/pgrep
chmod +x bin/* scripts/*.sh scripts/package-mods.py
for version in one two; do
  VERSION="$version" scripts/build.sh
done
if VERSION=bad FAIL=7 scripts/build.sh; then exit 1; else [[ $? == 7 ]]; fi
[[ "$(unzip -p build/Aeris-Debug.zip Aeris.app/Contents/version)" == two ]]
VERSION=three scripts/run.sh
[[ -s launched && ! -e "$(cat launched)" ]]
scripts/test.sh --parallel
if FAIL=8 scripts/test.sh --parallel; then exit 1; else [[ $? == 8 ]]; fi
[[ -z "$(find tmp -name 'aeris-*' -print)" ]]
[[ ! -e build/DerivedData && ! -e Packages/WispKit/.build ]]

mkdir -p stage/mods
touch stage/mods/tool.wispmod stage/first.dmg
python3 -I scripts/save-release.py stage
mv stage/{first,second}.dmg
python3 -I scripts/save-release.py stage
[[ -f build/release/second.dmg && ! -e build/release/first.dmg ]]
echo changed > build/release/second.dmg
if python3 -I scripts/save-release.py stage; then exit 1; fi
[[ "$(cat build/release/second.dmg)" == changed ]]
ln -s "$fixture/build/backups" build/release/link
if python3 -I scripts/save-release.py stage; then exit 1; fi
[[ -z "$(find build -name '*.app' -o -name '.pack-*' -o -name '.aeris-previous')" ]]
[[ "$(cat build/backups/profile)" == keep && "$(cat build/renderer.cpp)" == keep ]]
echo "Build, test and release cleanup checks passed."
