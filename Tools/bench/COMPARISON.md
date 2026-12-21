# Local browsing workload

From the repository root, build Aeris and run the comparison with Python 3 on macOS.

```sh
scripts/build.sh Release
python3 Tools/bench/compare.py --build Release --browsers Aeris Chrome Arc
```

The default browser for this script is Aeris only. Add browsers explicitly to compare installed copies in /Applications or ~/Applications. The command opens a temporary private benchmark window for Aeris and a loopback tab in each other requested browser. Those tabs remain open when the test ends. No websites or browser extensions need to be installed. The server binds to 127.0.0.1 with a random path, serves only the test document and receives timings on that path.

Keep the test window in front and leave the computer idle. Use the same machine, power source, zoom, display scale, window size, background load and comparable profiles with extensions off. Run on AC power with Low Power Mode off for baseline numbers. Repeat on battery as a separate series. For a publishable comparison, repeat at least five times, rotating browser order and reporting all runs, versions and profiles. If a page was hidden, a browser is missing or a run times out, discard the affected run and label the missing result.

Every browser receives the same fixed-size document. There is one warmup followed by seven repetitions of each task. The script waits for a frame before each task. Each reported interval runs from DOM mutation through synchronous style and layout reads. It excludes network time, idle waits, compositor presentation, startup and battery life.

- Reading lays out 120 sections, changes the font size, scrolls halfway and restores the original layout.
- Grades draws a 650-row table, filters passing grades, sorts and redraws the results.
- Gallery lays out 80 small SVG charts with 36 bars each, then changes from four columns to three.

Use the JSON samples alongside their medians. The separate `Tools/bench/run.sh` harness measures Aeris launch, tab switches, page loads and memory before and after sleep. Close Aeris before running that harness so helper attribution stays isolated.
