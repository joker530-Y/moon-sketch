"""Build the same JS driver against Mooncakes 0.1.0 and today's library."""
import hashlib
import os
from pathlib import Path
import shutil
import sys
import tempfile
import zipfile

from check_consumer import ROOT, run

sys.path.insert(0, str(ROOT / "experiments/peers"))
from build import PINS


def rehearse(tmp):
    module, version, digest = PINS["release"]
    home = Path(os.environ.get("MOON_HOME", Path.home() / ".moon"))
    archive = home / "registry/cache" / module / f"{version}.zip"
    if not archive.exists():
        (tmp / "moon.mod").write_text('name = "example/rehearsal"\n', encoding="utf-8")
        run(tmp, "moon", "add", f"{module}@{version}")
    if hashlib.sha256(archive.read_bytes()).hexdigest() != digest:
        raise ValueError("Historical archive mismatch")
    old = tmp / "old"
    with zipfile.ZipFile(archive) as z:
        z.extractall(old)
    shutil.copytree(ROOT / "cmd/study", old / "cmd/study")
    for folder in (old, ROOT):
        run(folder, "moon", "build", "cmd/study", "--target", "js", "--release")
    run(ROOT, "node", "tools/check_migration.mjs", old, ROOT)


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as work:
        rehearse(Path(work))
