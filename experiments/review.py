"""Pair P2.2.1 and current accuracy and stress observations by input identity."""
import csv
import math
import sys
from pathlib import Path


def index(path, fields):
    with path.open(encoding="utf-8-sig") as f:
        rows = list(csv.DictReader(f))
    result = {tuple(row[field] for field in fields.split()): row for row in rows}
    if len(result) != len(rows):
        raise ValueError(f"Duplicate row in {path}")
    return result


def match(left, right, fields, expected):
    a, b = index(left, fields), index(right, fields)
    if a.keys() != b.keys() or len(a) != expected:
        raise ValueError(f"Unmatched {left}, {right}")
    for key, row in a.items():
        if row["exact"] != b[key]["exact"]:
            raise ValueError(("input differs", key))
        yield row, b[key]


def report(base, current):
    lines = ["# P2.2.1 → P2.2.2", "",
             "[方法](../README.md) · [吞吐量与内存](trials.md) · [完整结果](results.md)", "",
             "## 连续双峰边界", "",
             "对照组及污染组给出 P90。加权组与展开组列出四种顺序下 P90 的最大绝对误差。", "",
             "| 样本数 | 模式 | 基线 | 新版 | 精确 P90 |", "|---:|---|---:|---:|---:|"]
    stress = list(match(current / "stress-base.csv", current / "stress-current.csv",
                        "n mode stride", 30))
    for n in (10000, 100000, 1000000):
        for mode in ("control", "outlier", "weighted", "repeated"):
            pairs = [(a, b) for a, b in stress if a["mode"] == mode and int(a["n"]) == n]
            doubled = mode in ("weighted", "repeated")
            expected = {1, 3, 7919, n - 1} if doubled else {7919}
            if {int(a["stride"]) for a, _ in pairs} != expected:
                raise ValueError((n, mode))
            # Compute both neighboring order statistics without the benchmark formula.
            copies = 2 if doubled else 1
            j, rem = divmod((n * copies - 1) * 9, 10)

            def value(i):
                k = i // copies
                return (10 if k < n * (900 if doubled else 901) // 1000 else 1000) + k / n

            exact = value(j) + (value(j + 1) - value(j)) * rem / 10
            for a, b in pairs:
                if any(r["p90"] != r["restored"] for r in (a, b)):
                    raise ValueError(("round trip", b))
                if not math.isclose(float(b["exact"]), exact, abs_tol=1e-10, rel_tol=0):
                    raise ValueError(("reference", b))
                if not abs(float(b["p90"]) - exact) < (1e-5 if doubled else .002):
                    raise ValueError(("gap", b))
                if not abs(float(b["cdf500"]) - (.9 if doubled else .901)) < 1e-9:
                    raise ValueError(("CDF", b))
            values = [max(abs(float(r["p90"]) - exact) if doubled else float(r["p90"])
                          for r in rows) for rows in zip(*pairs)]
            lines.append(f"| {n} | {mode} | {values[0]:.9g} | {values[1]:.9g} | {exact:.9f} |")
    accuracy = list(match(base / "accuracy.csv", current / "accuracy.csv",
                          "n seed type dist shards order q variant", 738))
    for a, b in accuracy:
        if a["type"] != "digest" and any(a[k] != b[k] for k in a):
            raise ValueError(("non-digest regression", a, b))
    lines.extend(["", "## 百万级常规样本", "",
                  "各分布取全部种子、顺序与分片下的最大值。共 738 行配对，非分位数记录的已有字段均一致。", "",
                  "| 分布 | P90 相对误差 | P99.9 相对误差 | 秩误差 | CDF 误差 |",
                  "|---|---:|---:|---:|---:|"])
    for dist in ("uniform", "bimodal", "lognormal", "pareto", "ties"):
        pairs = [(a, b) for a, b in accuracy if a["n"] == "1000000"
                 and a["type"] == "digest" and a["dist"] == dist]
        fields = [dist]
        for key, q in [("relativeError", "0.9"), ("relativeError", "0.999"),
                       ("rankError", None), ("cdfError", None)]:
            values = [max(float(r[key]) for r in rows if q is None or r["q"] == q)
                      for rows in zip(*pairs)]
            fields.append(" → ".join(f"{v:.5%}" for v in values))
        lines.append("| " + " | ".join(fields) + " |")
    (current / "comparison.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    report(Path(sys.argv[1]), Path(sys.argv[2]))
