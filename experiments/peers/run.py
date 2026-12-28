"""Run from a quiet Linux host after build.py. Use one child per measurement."""

import base64
import csv
import math
import os
import statistics as st
import subprocess
import sys
import tempfile
from pathlib import Path

from build import HERE, QUERIES

ROOT = Path(sys.argv[1]).resolve()
ALT = "--alternate" in sys.argv
if ALT:
    sys.argv.remove("--alternate")
OUT = HERE / "results"
OUT.mkdir(exist_ok=True)
NAMES = ["ours", "frequency", "distinct", "kit"]
SEEDS = [17, 43, 97]


def execute(name, algo, target, n, trial, skew, memory=False, wire=""):
    folder = ROOT / name / "_build" / target / "release/build/study/lab" / algo
    command = (
        ["node", "--expose-gc", folder / (algo + ".js")]
        if target == "js"
        else [folder / (algo + ".exe")]
    )
    env = dict(
        os.environ,
        TRIAL=str(trial),
        LARGE=str(int(n == 1000000)),
        MEM=str(int(memory)),
        SKEW=str(skew),
    )
    env.pop("WIRE", None)
    if wire:
        env["WIRE"] = wire
    with tempfile.TemporaryDirectory() as d:
        log = Path(d) / "rss"
        lines = subprocess.check_output(
            ["/usr/bin/time", "-o", log, "-f", "%M", *command],
            text=True,
            env=env,
            timeout=180,
        ).splitlines()
        peak = int(log.read_text().strip())
    if memory:
        return float(lines[0])
    assert len(lines) in (4, 6) and math.isfinite(float(lines[2]))
    values = list(map(float, lines[3].split(",")))
    assert all(map(math.isfinite, values))
    snapshot = lines[4] if len(lines) == 6 else ""
    restored = (
        list(map(float, lines[5].split(",")))
        if snapshot and lines[5] != "REJECT"
        else []
    )
    return values, snapshot, restored, float(lines[0]), float(lines[1]), peak


def errors(algo, n, skew, v):
    if algo == "cms":
        assert len(v) == 8192
        counts = [0] * 8192
        for j in range(n):
            counts[j % 16 if skew and j % 5 else j % 8192] += 1
        diff = [x - y for x, y in zip(v, counts)]
        return st.mean(map(abs, diff)), max(map(abs, diff)), sum(x < 0 for x in diff)
    if algo == "hll":
        assert len(v) == 1
        e = abs(v[0] / (10000 if skew else n) - 1)
        return e, e, v[0]
    assert len(v) == 4

    def point(j):
        return (
            (10000 if j < n * 901 // 1000 else 1000000) + j * 1000 // n if skew else j
        )

    errs = []
    for q, y in zip([0.5, 0.9, 0.95, 0.99], v):
        pos = (n - 1) * q
        x = point(int(pos)) + (pos % 1) * (point(int(pos) + 1) - point(int(pos)))
        errs.append(abs(y - x) / x)
    return st.mean(errs), max(errs), errs[1]


def save(file, rows):
    if ALT:
        file = "alt_" + file
    with (OUT / file).open("w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=rows[0], lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def compare():
    rows = []
    for target in ["native", "js"]:
        for algo in QUERIES:
            for n in [10000, 1000000] if algo == "quantile" else [1000000]:
                if ALT and n == 10000:
                    continue
                names = NAMES[:-1] if algo == "quantile" and n > 10000 else NAMES
                for skew in [0, 1]:
                    for trial in range(1, 4):
                        offset = (trial + skew) % len(names)
                        for name in names[offset:] + names[:offset]:
                            v, raw, r, w, t, peak = execute(
                                name, algo, target, n, trial, skew
                            )
                            assert not raw or v == r
                            mean, worst, extra = errors(algo, n, skew, v)
                            rows.append(
                                {
                                    "target": target,
                                    "algo": algo,
                                    "n": n,
                                    "skew": skew,
                                    "seed": SEEDS[trial - 1],
                                    "name": name,
                                    "mean": mean,
                                    "worst": worst,
                                    "extra": extra,
                                    "write_us": w,
                                    "read_us": t,
                                    "queries": QUERIES[algo],
                                    "peak_kib": peak,
                                    "wire_bytes": len(base64.b64decode(raw))
                                    if raw
                                    else "",
                                    "roundtrip": (v == r) if raw else "",
                                }
                            )
                    save("runs.csv", rows)
                    print(target, algo, n, skew, len(rows), flush=True)


def memory():
    rows = []
    for target in ["native", "js"]:
        for algo in QUERIES:
            if ALT and algo != "cms":
                continue
            for trial in range(1, 4):
                for name in NAMES[trial:] + NAMES[:trial]:
                    b = execute(name, algo, target, 10000, trial, 0, True)
                    rows.append(
                        {
                            "target": target,
                            "algo": algo,
                            "name": name,
                            "seed": SEEDS[trial - 1],
                            "bytes": b,
                        }
                    )
            save("memory.csv", rows)


def replay():
    """Recheck every Native quantile row using a sorted-array oracle."""
    with (OUT / ("alt_runs.csv" if ALT else "runs.csv")).open() as file:
        runs = [
            r
            for r in csv.DictReader(file)
            if r["target"] == "native" and r["algo"] == "quantile"
        ]
    rows = []
    for n, skew in sorted({(int(r["n"]), int(r["skew"])) for r in runs}):
        for row in runs:
            if (int(row["n"]), int(row["skew"])) != (n, skew):
                continue
            seed = int(row["seed"])
            trial = SEEDS.index(seed) + 1
            points = []
            for i in range(n):
                k = (7919 * i + seed) % n
                j = (k + 10 * k * k) % n if ALT else k
                points.append(
                    ((10000 if j < 0.901 * n else 1000000) + j * 1000 // n)
                    if skew
                    else j
                )
            points.sort()
            v, _, _, _, _, _ = execute(
                row["name"], "quantile", "native", n, trial, skew
            )
            errors = []
            for p, y in zip([50, 90, 95, 99], v):
                index, residual = divmod((n - 1) * p, 100)
                exact = (
                    points[index] * (100 - residual) + points[index + 1] * residual
                ) / 100
                errors.append(abs(y / exact - 1))
                rows.append(
                    {
                        "name": row["name"],
                        "n": n,
                        "skew": skew,
                        "seed": seed,
                        "p": p,
                        "exact": exact,
                        "estimate": y,
                    }
                )
            assert math.isclose(st.mean(errors), float(row["mean"]), abs_tol=1e-12)
    save("quantiles.csv", rows)


def compatibility():
    rows = []
    for writer, reader in [
        ("ours", "ours"),
        ("release", "ours"),
        ("ours", "release"),
        ("frequency", "frequency"),
        ("distinct", "distinct"),
        ("previous", "distinct"),
        ("distinct", "previous"),
    ]:
        for algo in QUERIES:
            for src, dst in [("native", "js"), ("js", "native")]:
                v, raw, *_ = execute(writer, algo, src, 10000, 1, 1)
                if not raw:
                    continue
                _, _, r, *_ = execute(reader, algo, dst, 10000, 1, 1, wire=raw)
                assert not r or len(r) == len(v)
                delta = max(abs(x - y) for x, y in zip(v, r)) if r else "REJECT"
                rows.append(
                    {
                        "writer": writer,
                        "reader": reader,
                        "algo": algo,
                        "src": src,
                        "dst": dst,
                        "size": len(base64.b64decode(raw)),
                        "max_delta": delta,
                    }
                )
    save("compat.csv", rows)


if __name__ == "__main__":
    defaults = ["compare", "memory"] if ALT else ["compare", "compatibility", "memory"]
    for step in sys.argv[2:] or defaults:
        {
            "compare": compare,
            "replay": replay,
            "memory": memory,
            "compatibility": compatibility,
        }[step]()
