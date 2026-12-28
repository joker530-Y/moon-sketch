"""Compare JS builds with matched input and balanced process order."""

import csv
import hashlib
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import zipfile
from itertools import permutations
from pathlib import Path

from build import HERE, PINS, ROOT

sys.path.insert(0, str(HERE.parent))
from trials import interval

BASE = "37387e6338d858a7c383e81615789b093e211cc3"
SORT = "  self.points.sort_by(fn(a, b) { a.mean.compare(b.mean) })"
INSERT = """  if self.pending == 1 {
    let last = self.points.pop().unwrap()
    let pos = self.mean_start(last.mean)
    if pos < self.points.length() && self.points[pos].mean == last.mean {
      self.points.push(last)
      self.points.sort_by(fn(a, b) { a.mean.compare(b.mean) })
    } else {
      self.points.insert(pos, last)
    }
  } else {
    self.points.sort_by(fn(a, b) { a.mean.compare(b.mean) })
  }"""


def prepare(root):
    module, version, sha = PINS["release"]
    archive = (
        Path(os.environ["MOON_HOME"]) / "registry/cache" / module / (version + ".zip")
    )
    if hashlib.sha256(archive.read_bytes()).hexdigest() != sha:
        raise ValueError("Unexpected release")
    with zipfile.ZipFile(archive) as package:
        package.extractall(root / "release")
    raw = subprocess.check_output(["git", "archive", "--format=zip", BASE], cwd=ROOT)
    with zipfile.ZipFile(io.BytesIO(raw)) as package:
        package.extractall(root / "p31")
    shutil.copytree(root / "p31" / "cmd/study", root / "release" / "cmd/study")
    shutil.copytree(root / "p31", root / "insert")
    f = root / "insert/tdigest/tdigest.mbt"
    text = f.read_text(encoding="utf8")
    assert text.count(SORT) == 1
    f.write_text(text.replace(SORT, INSERT), encoding="utf8")
    for build in ["release", "p31", "insert"]:
        subprocess.run(
            ["moon", "build", "cmd/study", "--target", "js", "--release"],
            cwd=root / build,
            check=True,
        )


def measure(root):
    rows = []
    for trial, order in enumerate(list(permutations(["release", "p31", "insert"])) * 2):
        checks = {}
        for name in order:
            data = json.loads(
                subprocess.check_output(
                    ["node", "--expose-gc", HERE / "mixed.mjs", root / name, str(trial)]
                )
            )
            for row in data:
                check = (row["checksum"], row["payload"])
                assert checks.setdefault(row["batch"], check) == check
                rows.append(dict(trial=trial, version=name, **row))
    with (HERE / "results/mixed.csv").open("w", newline="") as file:
        w = csv.DictWriter(file, fieldnames=rows[0], lineterminator="\n")
        w.writeheader()
        w.writerows(rows)
    for b in [1, 8, 64]:

        def times(name, b=b):
            return [r["ms"] for r in rows if r["version"] == name and r["batch"] == b]

        for old, new in [("release", "p31"), ("p31", "insert")]:
            print(
                b, old, new, interval([x / y for x, y in zip(times(old), times(new))])
            )


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as folder:
        prepare(Path(folder))
        measure(Path(folder))
