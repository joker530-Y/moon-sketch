"""Replay P3.2 against the current tree without overwriting the original results."""

import csv
import io
import json
import subprocess
import sys
import zipfile
from pathlib import Path

import build

BASE = "6365336fc6205bb225b7182bf0d49669dbbd4dd5"
OUT = build.HERE.parent / "tuning"
ROOT = build.ROOT
WORK = Path(sys.argv[1]).resolve()
OLD = WORK / "base"
ORDER = ("base", "current")


def baseline():
    raw = subprocess.check_output(["git", "archive", "--format=zip", BASE], cwd=ROOT)
    with zipfile.ZipFile(io.BytesIO(raw)) as z:
        z.extractall(OLD)


def save(name, rows):
    with (OUT / name).open("w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=rows[0], lineterminator="\n")
        w.writeheader()
        w.writerows(rows)


def mixed():
    import hashlib
    import os
    import shutil
    from itertools import permutations

    folders = {"base": OLD, "current": ROOT}
    release = sys.argv[2] == "release"
    if release:
        module, version, checksum = build.PINS["release"]
        archive = (
            Path(os.environ["MOON_HOME"])
            / "registry/cache"
            / module
            / (version + ".zip")
        )
        assert hashlib.sha256(archive.read_bytes()).hexdigest() == checksum
        folder = WORK / "release"
        with zipfile.ZipFile(archive) as package:
            package.extractall(folder)
        shutil.copytree(OLD / "cmd/study", folder / "cmd/study", dirs_exist_ok=True)
        folders["release"] = folder
    orders = list(permutations(folders))
    for folder in folders.values():
        subprocess.run(
            ["moon", "build", "cmd/study", "--target", "js", "--release"],
            cwd=folder,
            check=True,
        )
    rows = []
    for i in range(12):
        checks = {}
        for name in orders[i % len(orders)]:
            folder = folders[name]
            data = json.loads(
                subprocess.check_output(
                    ["node", "--expose-gc", build.HERE / "mixed.mjs", folder, str(i)]
                )
            )
            for row in data:
                key = row["batch"]
                value = (row["checksum"], row["payload"])
                assert checks.setdefault(key, value) == value
                rows.append(dict(version=name, trial=i, **row))
    save("release.csv" if release else "mixed.csv", rows)


def peers():
    import run

    for version, folder in zip(ORDER, (OLD, ROOT)):
        build.ROOT = folder
        build.build(WORK / "lab" / version, "ours")
    rows = []
    mem = []
    with (build.HERE / "results/runs.csv").open() as f:
        original = {
            (r["algo"], int(r["seed"]), int(r["skew"])): r
            for r in csv.DictReader(f)
            if r["name"] == "ours" and r["target"] == "js" and r["n"] == "1000000"
        }
    for algo in build.QUERIES:
        for trial in range(1, 7):
            seed = run.SEEDS[(trial - 1) % 3]
            order = ORDER[:: 1 if trial % 2 == 1 else -1]
            for skew in [0, 1]:
                checks = []
                for name in order:
                    run.ROOT = WORK / "lab" / name
                    v, raw, r, w, q, peak = run.execute(
                        "ours", algo, "js", 1000000, (trial - 1) % 3 + 1, skew
                    )
                    assert raw and v == r
                    checks.append((v, raw))
                    assert run.errors(algo, 1000000, skew, v) == tuple(
                        float(original[algo, seed, skew][k])
                        for k in ("mean", "worst", "extra")
                    )
                    rows.append(
                        {
                            "algo": algo,
                            "trial": trial,
                            "seed": seed,
                            "skew": skew,
                            "version": name,
                            "write_us": w,
                            "read_us": q,
                            "peak_kib": peak,
                        }
                    )
                assert checks[0] == checks[1]
            if algo == "quantile":
                for name in order:
                    run.ROOT = WORK / "lab" / name
                    b = run.execute(
                        "ours", algo, "js", 10000, (trial - 1) % 3 + 1, 0, True
                    )
                    mem.append(
                        {"trial": trial, "seed": seed, "version": name, "bytes": b}
                    )
        save("runs.csv", rows)
    save("memory.csv", mem)


def wire():
    import run

    run.ROOT = WORK / "lab" / "current"
    build.build(run.ROOT, "release")
    with (build.HERE / "results/compat.csv").open() as f:
        rows = [
            r
            for r in csv.DictReader(f)
            if r["writer"] in ("ours", "release") and r["reader"] in ("ours", "release")
        ]
    assert len(rows) == 18
    for row in rows:
        v, raw, *_ = run.execute(row["writer"], row["algo"], row["src"], 10000, 1, 1)
        _, _, r, *_ = run.execute(
            row["reader"], row["algo"], row["dst"], 10000, 1, 1, wire=raw
        )
        if row["max_delta"] == "REJECT":
            assert not r
        else:
            assert v == r
    print("Verified 18 release and cross-backend snapshot cases")


def accuracy():
    sys.path.insert(0, str(build.HERE.parent))
    import tempfile

    from query import SIZES, run, verify
    from query import save as save_matrix

    subprocess.run(
        ["moon", "build", "cmd/study", "--target", "js", "--release"],
        cwd=ROOT,
        check=True,
    )
    with tempfile.TemporaryDirectory() as folder:
        rows = []
        for n in SIZES:
            for seed in (17, 43, 97):
                rows.extend(
                    json.loads(
                        run(
                            "node",
                            "experiments/accuracy.mjs",
                            str(n),
                            str(seed),
                            "--digest-only",
                            cwd=ROOT,
                        )
                    )
                )
        output = Path(folder) / "accuracy.csv"
        save_matrix(output, rows)
        assert (
            output.read_text() == (OLD / "experiments/robust/current.csv").read_text()
        )
        verify(output, digest_only=True)
    for root in (ROOT, OLD):
        run("moon", "build", "cmd/study", "--target", "js", "--release", cwd=root)
    run("node", "experiments/peers/parity.mjs", OLD, cwd=ROOT)
    args = ("moon", "run", "cmd/stress", "--target", "js", "--release")
    assert run(*args, cwd=ROOT) == run(*args, cwd=OLD)
    print("P3.2 stress and weighted snapshot parity passed")


if __name__ == "__main__":
    if sys.argv[2] in ("mixed", "peers", "accuracy", "release"):
        baseline()
    {
        "release": mixed,
        "mixed": mixed,
        "peers": peers,
        "accuracy": accuracy,
        "wire": wire,
    }[sys.argv[2]]()
