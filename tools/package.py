#!/usr/bin/env python3
"""Build dist/paws.fastscroll/ (drop-in mod folder) and dist/paws.fastscroll.zip (the same folder, zipped).

The zip is reproducible: sorted entries, fixed timestamps and permissions.
"""
import json
from pathlib import Path
import shutil
import subprocess
import sys
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"
NAME = "paws.fastscroll"
FOLDER = DIST / NAME
ARCHIVE = DIST / f"{NAME}.zip"
TIMESTAMP = (2026, 12, 9, 0, 0, 0)


def sources():
    """(path in the package, path on disk) for every file that ships."""
    files = [ROOT / "mod.json", ROOT / "README.md", ROOT / "LICENSE"]
    files += sorted(path for path in (ROOT / "mod").rglob("*") if path.is_file())
    return [(path.relative_to(ROOT).as_posix(), path) for path in files]


def main():
    # refuse to package something the static checks reject
    if subprocess.run([sys.executable, str(ROOT / "tools/check.py")]).returncode:
        raise SystemExit("check.py failed, not packaging")

    json.loads((ROOT / "mod.json").read_text())  # must parse
    shutil.rmtree(FOLDER, ignore_errors=True)
    ARCHIVE.unlink(missing_ok=True)
    FOLDER.mkdir(parents=True)

    entries = sources()
    for relative, path in entries:
        target = FOLDER / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(path, target)

    # zip the folder we just built, so the two can't differ
    with ZipFile(ARCHIVE, "w", compression=ZIP_DEFLATED) as archive:
        for relative, _ in entries:
            entry = ZipInfo(f"{NAME}/{relative}", TIMESTAMP)
            entry.compress_type = ZIP_DEFLATED
            entry.external_attr = 0o100644 << 16
            archive.writestr(entry, (FOLDER / relative).read_bytes())

    print(FOLDER)
    print(ARCHIVE)


if __name__ == "__main__":
    main()
