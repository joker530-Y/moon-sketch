"""Run from the repository root with two prebuilt JS Release study bridges."""
import csv
import json
import math
import subprocess
import sys
from pathlib import Path
from statistics import median

from trials import interval
from verify import verify

REFERENCE = "b3704682b61325dc3fdac35b4df3a13c7dbf12cb"
SIZES = (10000, 100000, 1000000)


def run(*args, cwd="."):
    return subprocess.check_output(args, cwd=cwd, encoding="utf-8").strip()


def save(path, rows):
    with path.open("w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=rows[0].keys(), lineterminator="\n")
        writer.writeheader()
        writer.writerows(rows)


def measure(reference):
    rows = []
    for n in SIZES:
        for trial in range(1, 11):
            versions = [("base", reference), ("current", ".")]
            if trial % 2 == 0:
                versions.reverse()
            for version, folder in versions:
                row = json.loads(run("node", "--expose-gc", "experiments/perf.mjs",
                                     "digest", str(n), str(trial), folder, "--query-study"))
                if row["n"] != n or row["queries"] != 100000:
                    raise ValueError(row)
                expected = (row["payload"] // 17 + 1) * 8 if version == "current" else 0
                if (row["quantileBytes"], row["bothBytes"]) != (expected, 2 * expected):
                    raise ValueError(("index bytes", row))
                rows.append(dict(version=version, trial=trial, **row))
            for field in ("checksum", "cdfSum", "mixedSum", "snapshot", "payload"):
                if rows[-1][field] != rows[-2][field]:
                    raise ValueError(("pair mismatch", n, trial, field))
        print("Completed ten pairs at", n, flush=True)
    return rows


def accuracy(out):
    rows = []
    for n in SIZES:
        for seed in (17, 43, 97):
            rows.extend(json.loads(run("node", "experiments/accuracy.mjs", str(n),
                                       str(seed), "--digest-only")))
    with Path("experiments/review/accuracy.csv").open(encoding="utf-8") as f:
        baseline = [r for r in csv.DictReader(f) if r["type"] == "digest"]
    if len(rows) != 675 or len(rows) != len(baseline):
        raise ValueError("Incomplete accuracy matrix")
    for old, new in zip(baseline, rows):
        for key, value in new.items():
            if (old[key] if isinstance(value, str) else float(old[key])) != value:
                raise ValueError(("accuracy drift", key, old, new))
    save(out / "accuracy.csv", rows)
    verify(out / "accuracy.csv", digest_only=True)
    stress = run("moon", "run", "cmd/stress", "--target", "js", "--release")
    if stress != Path("experiments/review/stress-current.csv").read_text().strip():
        raise ValueError("Stress results differ from P2.2.2")
    (out / "stress.csv").write_text(stress + "\n", encoding="utf-8")


def report(rows):
    lines = ["# t-digest · P2.2.2 → P2.2.3", "",
             "[方法](../README.md) · [原始数据](paired.csv) · [精度](accuracy.csv) · [边界](stress.csv)", "",
             "每个规模交替运行十对 JS Release 进程。吞吐量为百万次/秒，混合负载以一写一查为一次。"
             "两列吞吐量分别取中位数，倍数取逐轮比值的中位数。", "",
             "| 样本量 | 操作 | 基线 | 新版 | 倍数 | 95% 配对重采样区间 |",
             "|---:|---|---:|---:|---:|---:|"]
    memory = []
    for n in reversed(SIZES):
        groups = [sorted((r for r in rows if r["n"] == n and r["version"] == v),
                         key=lambda r: r["trial"]) for v in ("base", "current")]
        for key, label in [("read", "分位数"), ("cdf", "CDF"), ("write", "写入"), ("mixed", "一写一查")]:
            a, b = [[r[key] for r in group] for group in groups]
            if not all(math.isfinite(x) and x > 0 for x in a + b):
                raise ValueError(key)
            mid, lo, hi = interval([y / x for x, y in zip(a, b)])
            lines.append(f"| {n} | {label} | {median(a)/1e6:.3f} | {median(b)/1e6:.3f} | "
                         f"{mid:.3f}× | {lo:.3f}–{hi:.3f} |")
        example = groups[1][0]
        peaks = " → ".join(f"{median(r['peakBytes'] for r in group)/2**20:.2f}" for group in groups)
        memory.append(f"| {n} | {example['payload']} | {example['quantileBytes']} | "
                      f"{example['bothBytes']} | {example['snapshot']} | {peaks} |")
    lines.extend(["", "索引单独计量。峰值 RSS 覆盖预热、写入、分位数和 CDF 查询，截止到混合负载之前。", "",
                  "| 样本量 | 质心 B | 单索引 B | 双索引 B | 快照 B | 峰值 RSS MiB |",
                  "|---:|---:|---:|---:|---:|---:|", *memory, "",
                  "675 行分位数和 CDF 指标、30 行边界实验均与 P2.2.2 一致。"])
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    reference, output = map(Path, sys.argv[1:])
    if run("git", "rev-parse", "HEAD", cwd=reference) != REFERENCE:
        raise ValueError("Expected P2.2.2 baseline")
    output.mkdir(parents=True, exist_ok=True)
    data = measure(reference)
    save(output / "paired.csv", data)
    accuracy(output)
    (output / "results.md").write_text(report(data), encoding="utf-8")
