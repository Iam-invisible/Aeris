"""Replace only the last unmodified release once the new package passes its checks."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

MARKER = ".aeris-outputs.json"


def inventory(folder):
    entries = {}
    for path in folder.rglob("*"):
        if path.is_symlink():
            raise SystemExit(f"Refusing to replace a release containing a link: {path}")
        if path == folder / MARKER or path.name == ".DS_Store":
            continue
        name = str(path.relative_to(folder))
        entries[name] = None if path.is_dir() else hashlib.sha256(path.read_bytes()).hexdigest()
    return entries


def save(source):
    build = Path("build")
    target = build / "release"
    if build.is_symlink() or target.is_symlink():
        raise SystemExit("Expected local build and release directories")
    # Stage on the destination volume so the final renames cannot cross devices.
    with tempfile.TemporaryDirectory(dir=build, prefix=".pack-") as tmp:
        staged = Path(tmp) / "next"
        subprocess.run(["ditto", source, staged], check=True)
        (staged / MARKER).write_text(json.dumps(inventory(staged), sort_keys=True))
        if not target.exists():
            staged.rename(target)
            return
        previous = inventory(target)
        marker = target / MARKER
        if previous or marker.exists():
            if not marker.is_file() or json.loads(marker.read_text()) != previous:
                raise SystemExit("Move changed or unrecognized files out of build/release before replacing it.")
        backup = build / ".aeris-previous"
        if backup.exists() or backup.is_symlink():
            raise SystemExit(f"Check the interrupted release in {backup} before continuing.")
        target.rename(backup)
        try:
            staged.rename(target)
        except BaseException:
            backup.rename(target)
            raise
        shutil.rmtree(backup)


if __name__ == "__main__":
    save(Path(sys.argv[1]))
