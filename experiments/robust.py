"""Compare the immutable Mooncakes 0.1.0 ZIP with the working tree."""
import hashlib
import json
import os
import shutil
import sys
import tempfile
import zipfile
from pathlib import Path

from query import run, save, verify

SHA = "e6161d6c4c94d12078f509cc0146df26162fe875c91b0fdfd5740a9c34b1f396"


def compare(base, out):
    for root in (base, Path(".")):
        run("moon", "build", "cmd/study", "--target", "js", "--release", cwd=root)
    pairs = []
    for trial in range(1, 11):
        roots = [("release", base), ("current", Path("."))]
        for label, root in roots if trial % 2 else reversed(roots):
            data = json.loads(run("node", "--expose-gc", "experiments/perf.mjs",
                                  "digest", "1000000", str(trial), root, "--query-study"))
            pairs.append(dict(version=label, trial=trial, **data))
    save(out / "paired.csv", pairs)
    data = json.loads(run("node", "experiments/robust.mjs", base))
    for key, rows in data.items():
        save(out / (key + ".csv"), rows)
    (base / "experiments").mkdir()
    for name in ["accuracy.mjs", "config.mjs"]:
        shutil.copy(Path("experiments") / name, base / "experiments")
    for label, root in roots:
        rows = []
        for n in (10000, 100000, 1000000):
            for seed in (17, 43, 97):
                rows.extend(json.loads(run("node", "experiments/accuracy.mjs", str(n),
                                           str(seed), "--digest-only", cwd=root)))
        output = out / (label + ".csv")
        save(output, rows)
        verify(output, digest_only=True)


if __name__ == "__main__":
    home = Path(os.environ.get("MOON_HOME", Path.home() / ".moon"))
    archive = Path(sys.argv[1]) if len(sys.argv) > 1 else (
        home / "registry/cache/joker530-Y/moon-sketch/0.1.0.zip")
    if hashlib.sha256(archive.read_bytes()).hexdigest() != SHA:
        raise ValueError("Expected the original Mooncakes 0.1.0 archive")
    output = Path("experiments/robust")
    output.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory() as folder:
        base = Path(folder)
        with zipfile.ZipFile(archive) as package:
            package.extractall(base)
        shutil.copytree("cmd/study", base / "cmd/study")
        compare(base, output)
