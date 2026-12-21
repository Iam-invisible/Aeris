#!/usr/bin/env python3
"""Run the same local foreground workload in Aeris, Chrome and Arc on macOS."""
import argparse
from datetime import datetime, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import math
import os
from pathlib import Path
import platform
import plistlib
import secrets
import statistics
import subprocess
import tempfile
import threading

HERE = Path(__file__).resolve().parent
APPS = {"Chrome": "Google Chrome.app", "Arc": "Arc.app"}


def bundle(browser, build, scratch):
    if browser == "Aeris":
        archive = HERE.parents[1] / "build" / f"Aeris-{build}.zip"
        if archive.is_file():
            subprocess.run(["ditto", "-x", "-k", archive, scratch], check=True)
        return Path(scratch) / "Aeris.app"
    return next((base / APPS[browser] for base in [Path("/Applications"), Path.home() / "Applications"]
                 if (base / APPS[browser]).is_dir()), None)


def measure(browser, path, build):
    done = threading.Event()
    route = "/" + secrets.token_hex(16)
    html = (HERE / "workload.html").read_bytes()
    result = {}
    requested = threading.Event()
    with (path / "Contents/Info.plist").open("rb") as info:
        result["version"] = plistlib.load(info).get("CFBundleShortVersionString", "unknown")

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            if self.path != route:
                return self.send_error(404)
            requested.set()
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Length", str(len(html)))
            self.end_headers()
            self.wfile.write(html)

        def do_POST(self):
            if self.path != route or done.is_set():
                return self.send_error(404)
            try:
                length = int(self.headers.get("Content-Length", "0"))
                if not 0 < length < 4096:
                    raise ValueError()
                data = json.loads(self.rfile.read(length))
                if data.get("failed") is True:
                    result["status"] = "Workload interrupted"
                    self.send_response(204)
                    self.end_headers()
                    done.set()
                    return
                for key in ("reading", "grades", "gallery"):
                    seq = data[key]
                    if not isinstance(seq, list) or len(seq) != 7 or not all(math.isfinite(x) and x >= 0 for x in seq):
                        raise ValueError()
                result["samplesMs"] = {key: data[key] for key in ("reading", "grades", "gallery")}
                result["medianMs"] = {k: round(statistics.median(seq), 2) for k, seq in result["samplesMs"].items()}
            except (TypeError, KeyError, ValueError, OverflowError):
                return self.send_error(400)
            self.send_response(204)
            self.end_headers()
            done.set()

    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server, tempfile.TemporaryDirectory() as tmp:
        url = f"http://127.0.0.1:{server.server_port}{route}"
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            if browser == "Aeris":
                env = dict(os.environ, WISP_BENCH_OUTPUT=str(Path(tmp) / "report.json"),
                           WISP_BENCH_TABS="1", WISP_BENCH_URL_TEMPLATE=url)
                result["build"] = build
                subprocess.run([path / "Contents/MacOS/Aeris"], env=env, check=True, timeout=45,
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            else:
                subprocess.run(["open", "-a", str(path), url], check=True)
            if not done.wait(3 if browser == "Aeris" else 35):
                result["status"] = "No foreground result" if requested.is_set() else "Page never requested"
        finally:
            server.shutdown()
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build", choices=["Release", "Debug"], default="Release")
    parser.add_argument("--browsers", nargs="+", choices=["Aeris", *APPS], default=["Aeris"])
    options = parser.parse_args()
    report = {"utc": datetime.now(timezone.utc).isoformat(), "macOS": platform.mac_ver()[0],
              "processor": subprocess.check_output(["sysctl", "-n", "machdep.cpu.brand_string"], text=True).strip(),
              "results": {}}
    for browser in options.browsers:
        with tempfile.TemporaryDirectory() as scratch:
            try:
                path = bundle(browser, options.build, scratch)
                if not path or not path.exists():
                    result = {"status": "Build missing" if browser == "Aeris" else "Not installed"}
                else:
                    result = measure(browser, path, options.build)
            except (OSError, subprocess.SubprocessError) as error:
                result = {"status": type(error).__name__}
            finally:
                if browser == "Aeris":
                    subprocess.run([HERE.parents[1] / "scripts/unregister-temp.sh", Path(scratch) / "Aeris.app"])
        report["results"][browser] = result
    print(json.dumps(report, indent=2))


if __name__ == "__main__":
    main()
