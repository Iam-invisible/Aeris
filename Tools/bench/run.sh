#!/usr/bin/env bash
# Aeris benchmark: launch time, memory at 1/10/50 tabs, tab-switch and page-load times.
#
#   Tools/bench/run.sh            # Release build, 5 launch runs + one full run
#   Tools/bench/run.sh --debug    # use the Debug build instead (numbers are worse; for quick checks)
#
# Pages come from a local server with generated test pages, so results don't depend on the internet.
# The app runs in benchmark mode (WISP_BENCH_OUTPUT): a private window, no history, no saved session.
# Quit Aeris before running. Results print as JSON and as rows to paste into docs/PERFORMANCE.md.
set -euo pipefail
cd "$(dirname "$0")/../.."

CONFIG=Release
[ "${1:-}" = "--debug" ] && CONFIG=Debug
PORT=8770
TABS="${WISP_BENCH_TABS:-1,10,50}"

if pgrep -x Aeris >/dev/null && [[ "${WISP_BENCH_CONCURRENT:-0}" != 1 ]]; then
  echo "Quit Aeris first (the benchmark launches its own copy)." >&2
  exit 1
fi

WORK="$(mktemp -d -t wisp-bench)"
SERVER_PID=""
cleanup() {
  if [ -n "$SERVER_PID" ]; then
    kill "$SERVER_PID" 2>/dev/null || true
    wait "$SERVER_PID" 2>/dev/null || true
  fi
  scripts/unregister-temp.sh "$WORK/Aeris.app"
  rm -rf "$WORK"
}
trap cleanup EXIT

if [[ -n "${WISP_BENCH_APP:-}" ]]; then
  APP="$WISP_BENCH_APP"
  codesign --verify --deep --strict "$APP"
else
  scripts/build.sh "$CONFIG"
  ditto -x -k "build/Aeris-$CONFIG.zip" "$WORK"
  APP="$WORK/Aeris.app"
fi
BIN="$APP/Contents/MacOS/Aeris"

# 50 medium-sized pages: headings, ~40 paragraphs, a table, inline SVG and CSS (about 40 KB each).
mkdir -p "$WORK/site"
python3 -I - "$WORK/site" <<'PY'
import sys, os
out = sys.argv[1]
para = ("Aeris benchmark text. " * 12).strip()
for n in range(1, 51):
    rows = "".join(f"<tr><td>{n}-{i}</td><td>{i*n}</td><td>{para[:40]}</td></tr>" for i in range(40))
    paras = "".join(f"<h2>Section {i}</h2><p>{para} {i}</p>" for i in range(40))
    svg = "".join(f'<circle cx="{(i*37)%600}" cy="{(i*53)%200}" r="{5+i%20}" fill="hsl({i*17%360},70%,60%)"/>' for i in range(60))
    html = f"""<!doctype html><html><head><meta charset="utf-8"><title>Bench page {n}</title>
<style>body{{font:16px -apple-system,system-ui;max-width:860px;margin:40px auto;line-height:1.5}}
table{{border-collapse:collapse;width:100%}}td{{border:1px solid #ddd;padding:4px}}h2{{color:hsl({n*7%360},50%,40%)}}</style>
</head><body><h1>Bench page {n}</h1><svg width="600" height="200">{svg}</svg>{paras}<table>{rows}</table></body></html>"""
    open(os.path.join(out, f"page-{n}.html"), "w").write(html)
PY
python3 -I -m http.server "$PORT" --bind 127.0.0.1 --directory "$WORK/site" >/dev/null 2>&1 &
SERVER_PID=$!
sleep 1
kill -0 "$SERVER_PID" || { echo "Local benchmark server failed to start." >&2; exit 1; }

run_app() { # $1 = output file, $2 = tab counts
  WISP_BENCH_OUTPUT="$1" WISP_BENCH_TABS="$2" \
  WISP_BENCH_URL_TEMPLATE="http://127.0.0.1:$PORT/page-%d.html" "$BIN" >/dev/null 2>&1
}

echo "Launch runs…"
LAUNCHES=()
for i in 1 2 3 4 5; do
  run_app "$WORK/launch-$i.json" ""
  LAUNCHES+=("$(python3 -I -c 'import json,sys; print(round(json.load(open(sys.argv[1]))["launchMs"]))' "$WORK/launch-$i.json")")
done

echo "Full run ($TABS tabs)…"
run_app "$WORK/full.json" "$TABS"

python3 -I - "$WORK/full.json" "$CONFIG" "$(du -sh "$APP" | cut -f1)" "${LAUNCHES[@]}" <<'PY'
import json, sys, statistics, datetime
report = json.load(open(sys.argv[1]))
config, size, launches = sys.argv[2], sys.argv[3], [float(x) for x in sys.argv[4:]]
print(json.dumps(report, indent=2))
today = datetime.date.today().isoformat()
b = f"{config}, Tools/bench"
print("\nRows for docs/PERFORMANCE.md:")
print(f"| {today} | {b} | App bundle size | {size} | |")
print(f"| {today} | {b} | Launch → first window (warm) | {statistics.median(launches):.0f} ms | median of {len(launches)}: {', '.join(f'{x:.0f}' for x in launches)} |")
print(f"| {today} | {b} | UI process, idle, 1 window | {report['idleUIFootprintMB']} MB | |")
for s in report["stages"]:
    switch = f", tab switch {s['tabSwitchMedianMs']} ms median / {s['tabSwitchP95Ms']} ms p95" if s.get("tabSwitchMedianMs") is not None else ""
    print(f"| {today} | {b} | {s['tabs']} tabs, all awake | UI {s['uiFootprintMB']} MB + WebKit {s['webKitFootprintMB']} MB | {s['webContentProcesses']} WebContent processes, page load {s['pageLoadMedianMs']} ms median{switch} |")
a = report.get("afterSleep")
if a:
    print(f"| {today} | {b} | {a['tabs']} tabs, background asleep | UI {a['uiFootprintMB']} MB + WebKit {a['webKitFootprintMB']} MB | {a['webContentProcesses']} WebContent processes |")
PY
