"""Summarize ten matched runs. Keep both complete builds in each resampled pair."""
import csv
import math
import random
import sys
from statistics import median
from pathlib import Path


def interval(values):
    rng = random.Random(222)
    draws = sorted(median(rng.choices(values, k=len(values))) for _ in range(10000))
    return median(values), draws[249], draws[9749]


def summarize(rows):
    names = ["digest", "bloom", "cms", "wide", "hll"]
    table = {(r["name"], int(r["trial"]), r["version"]): r for r in rows}
    expected = {(n, i, v) for n in names for i in range(1, 11) for v in ("base", "current")}
    if set(table) != expected or len(rows) != len(expected):
        raise ValueError("Expected ten complete pairs for each implementation")
    lines = ["# P2.2.1 → P2.2.2 · JS Release", "",
             "每轮百万条，十对独立进程。吞吐量单位为百万次/秒，倍数为逐轮比值的中位数。"
             "括号内是 10,000 次配对重采样的 95% 百分位区间。内存列给出中位数。", "",
             "| 实现 | 写入 | 写入倍数 | 查询 | 查询倍数 | V8 分配 MiB | 峰值 RSS MiB | 留存 KiB |",
             "|---|---:|---:|---:|---:|---:|---:|---:|"]
    for name in names:
        pairs = [[table[name, i, v] for v in ("base", "current")] for i in range(1, 11)]

        def samples(key):
            return [[float(row[key]) for row in pair] for pair in pairs]

        def compare(key, divisor):
            return " → ".join(f"{median(a)/divisor:.3f}" for a in zip(*samples(key)))

        def ratio(key):
            pairs = samples(key)
            if any(not math.isfinite(x) or x <= 0 for pair in pairs for x in pair):
                raise ValueError(key)
            mid, lo, hi = interval([y / x for x, y in pairs])
            return f"{mid:.3f}× ({lo:.3f}–{hi:.3f})"

        lines.append("| " + " | ".join([
            name, compare("write", 1e6), ratio("write"), compare("read", 1e6), ratio("read"),
            compare("allocatedBytes", 2**20), compare("peakBytes", 2**20),
            compare("retainedBytes", 1024)]) + " |")
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    root = Path(sys.argv[1])
    with (root / "paired.csv").open(encoding="utf-8") as f:
        (root / "trials.md").write_text(summarize(list(csv.DictReader(f))), encoding="utf-8")
