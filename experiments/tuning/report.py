"""Regenerate paired performance tables, checking recorded observations."""

import csv
import sys
from pathlib import Path
from statistics import median

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from trials import interval

followup = "--followup" in sys.argv
if followup:
    HERE = HERE.parent / "followup"
lines = [
    "# P3.2.2 配对复测" if followup else "# P3.2.1 配对复测",
    "",
    "[方法与限制](README.md) · 速率为百万次/秒，内存单位见行名。倍数按配对样本求中位数。",
    "",
    "| 指标 | 基线 | 新版 | 新版 / 基线 | 95% 重采样区间 |",
    "|---|---:|---:|---:|---:|",
]


def compare(file, label, metric, size, subset, baseline="base", count=12):
    with (HERE / (file + ".csv")).open() as f:
        matches = [
            r for r in csv.DictReader(f) if all(r[k] == v for k, v in subset.items())
        ]

    def select(version):
        entries = [r for r in matches if r["version"] == version]
        pairs = {(r["trial"], r.get("skew", "")): r for r in entries}
        assert len(entries) == len(pairs) == count
        return pairs

    a, b = select(baseline), select("current")
    assert a.keys() == b.keys()
    for key in a:
        for field in ["seed", "checksum", "payload", "length"]:
            assert a[key].get(field) == b[key].get(field)

    def series(data):
        values = [float(data[k][metric]) for k in sorted(data)]
        assert min(values) > 0
        return [size / x if size else x for x in values]

    x, y = series(a), series(b)
    mid, lo, hi = interval([v / u for u, v in zip(x, y)])
    lines.append(
        f"| {label} | {median(x):.4f} | {median(y):.4f} | {mid:.3f}× | {lo:.3f}–{hi:.3f} |"
    )


for name, n in [("cms", 100000), ("hll", 512), ("quantile", 50000)]:
    compare("runs", name + " 写入", "write_us", 1000000, {"algo": name})
    compare("runs", name + " 查询", "read_us", n, {"algo": name})
    compare("runs", name + " 峰值 RSS KiB", "peak_kib", 0, {"algo": name})
compare("memory", "分位数留存 B", "bytes", 0, {}, count=6)
for file, base, label in [
    ("mixed", "base", "P3.2 双版本"),
    ("release", "base", "P3.2 三版本"),
    ("release", "release", "0.1.0 三版本"),
]:
    if followup and file == "mixed":
        continue
    if followup and base == "base":
        label = "P3.2.1 三版本"
    for batch in ["1", "8", "64"]:
        compare(file, f"{label} {batch} 写一查", "ms", 32.768, {"batch": batch}, base)

if followup:
    with (HERE / "keys.csv").open() as f:
        rows = list(csv.DictReader(f))
    assert len(rows) == 48
    lines.extend(
        [
            "",
            "## 同轮 JS 写入（百万条/秒）",
            "",
            "| 项目 | CMS | HLL |",
            "|---|---:|---:|",
        ]
    )
    for name in ["ours", "frequency", "distinct", "kit"]:
        fields = []
        for algo in ["cms", "hll"]:
            cases = [r for r in rows if r["name"] == name and r["algo"] == algo]
            assert {(int(r["seed"]), int(r["skew"])) for r in cases} == {
                (s, k) for s in (17, 43, 97) for k in (0, 1)
            }
            fields.append(
                f"{median(1000000 / float(r['write_us']) for r in cases):.3f}"
            )
        lines.append("| " + " | ".join([name, *fields]) + " |")

(HERE / "tables.md").write_text("\n".join(lines) + "\n", encoding="utf8", newline="\n")
