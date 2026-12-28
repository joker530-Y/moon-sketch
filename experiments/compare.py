"""Pair the fixed P2.2 CSV baseline with a complete local experiment."""
import csv
import json
import sys
from pathlib import Path
from statistics import median


def read(folder, name):
    with (folder / (name + ".csv")).open(encoding="utf-8") as source:
        return list(csv.DictReader(source))


def select(rows, **filters):
    return [r for r in rows if all(r[k] == str(v) for k, v in filters.items())]


def middle(rows, field):
    return median(float(r[field]) for r in rows)


def worst(rows, field):
    return max(float(r[field]) for r in rows)


def digest_key(row):
    return tuple(row[k] for k in ("n", "dist", "seed", "shards", "order", "q"))


def compare(base, current):
    env = [json.loads((p / "environment.json").read_text()) for p in (base, current)]
    if env[0] != env[1]:
        print("Environment differs from the recorded baseline", file=sys.stderr)
    performance = [read(p, "performance") for p in (base, current)]
    accuracy = [read(p, "accuracy") for p in (base, current)]
    digests = [{digest_key(r): r for r in select(a, type="digest")} for a in accuracy]
    if len(digests[0]) != 675 or digests[0].keys() != digests[1].keys():
        raise ValueError("Expected 675 paired quantiles")
    for key, row in digests[0].items():
        if row["exact"] != digests[1][key]["exact"]:
            raise ValueError(("Input mismatch", key))
    lines = ["# P2.2 与 P2.2.1 对照", "",
             "[方法](../README.md) · [基线](../results/results.md) · [优化后](results.md)", "",
             "箭头左侧为基线，右侧为优化后。packed 和 wide 均以原版 cms 为基线。"
             "写入、查询和内存采用五次中位数。速度变化按未舍入数值计算。", ""]
    if (current / "paired.csv").is_file():
        paired = read(current, "paired")
        lines.extend(["## 百万级交替复测", "",
                      "同机连续运行四轮，奇数轮先旧后新，偶数轮先新后旧。"
                      "此处只比较相同参数。速度倍数为各轮新旧比值的中位数。", "",
                      "| 实现 | 写入 M/s | 逐轮写入倍数 | 查询 M/s | 留存 KiB | 峰值 RSS MiB |",
                      "|---|---:|---:|---:|---:|---:|"])
        for name in ["bloom", "cms", "digest", "hll"]:
            old, new = [select(paired, version=v, name=name) for v in ("base", "current")]
            if [r["trial"] for r in old] != ["1","2","3","4"] or [r["trial"] for r in new] != ["1","2","3","4"]:
                raise ValueError(("Missing pair", name))
            def measure(field, divisor):
                return " → ".join(f"{middle(r, field)/divisor:.3f}" for r in (old, new))
            ratio = median(float(y["write"])/float(x["write"]) for x,y in zip(old,new))
            lines.append("| " + " | ".join([name, measure("write",1e6), f"{ratio:.2f}×",
                          measure("read",1e6), measure("retainedBytes",1024),
                          measure("peakBytes",1048576)]) + " |")
        lines.append("")
    for n in [1000000, 100000, 10000]:
        lines.extend([f"## {n:,} 条事件", "",
                      "| 实现 | 写入 M/s | 写入变化 | 查询 M/s | 留存 KiB | 峰值 RSS MiB |",
                      "|---|---:|---:|---:|---:|---:|"])
        for name in ["bloom", "hll", "cms", "packed", "wide", "digest", "cuckoo", "set", "map", "sorted"]:
            original = "cms" if name in ("packed", "wide") else name
            a = select(performance[0], n=n, name=original)
            b = select(performance[1], n=n, name=name)
            if not len(a) == len(b) == 5:
                raise ValueError((n, name))
            def pair(field, unit, digits):
                return " → ".join(f"{middle(rows, field)/unit:.{digits}f}" for rows in (a, b))
            change = middle(b, "writesPerSecond") / middle(a, "writesPerSecond") - 1
            cells = [name, pair("writesPerSecond", 1e6, 3), f"{change:+.1%}",
                     pair("readsPerSecond", 1e6, 4), pair("retained", 1024, 1),
                     pair("after_peak", 1048576, 1)]
            lines.append("| " + " | ".join(cells) + " |")
        lines.extend(["", "| 分布 | P90 最大相对误差 | P99.9 最大相对误差 | 最大秩误差 | 最大 CDF 误差 |",
                      "|---|---:|---:|---:|---:|"])
        for dist in ["bimodal", "uniform", "lognormal", "pareto", "ties"]:
            rows = [select(a, n=n, type="digest", dist=dist) for a in accuracy]
            def errors(field, **filters):
                return " → ".join(f"{worst(select(r, **filters), field):.4%}" for r in rows)
            cells = [dist, errors("relativeError", q=0.9), errors("relativeError", q=0.999),
                     errors("rankError"), errors("cdfError")]
            lines.append("| " + " | ".join(cells) + " |")
        lines.extend(["", "| 频次分布 | 逐键求和高估中位数（原版 → wide） | 最大单键高估 | 最低 P@10 | wide 最大载荷 B |",
                      "|---|---:|---:|---:|---:|"])
        for dist in ["uniform", "zipf"]:
            rows = [select(a, type="frequency", n=n, dist=dist) for a in accuracy]
            old, variants = rows
            wide = select(variants, variant="wide")
            for ref in old:
                for variant in ["cms", "packed"]:
                    check, = select(variants, seed=ref["seed"], variant=variant)
                    for field in ["keys", "excessRatio", "worst", "precisionAt10", "recallAt10"]:
                        if ref[field] != check[field]:
                            raise ValueError((n, dist, variant, field))
            lines.append("| " + " | ".join([
                dist, " → ".join(f"{middle(r, 'excessRatio'):.4%}" for r in (old, wide)),
                " → ".join(str(int(worst(r, "worst"))) for r in (old, wide)),
                " → ".join(f"{min(float(x['precisionAt10']) for x in r):.0%}" for r in (old, wide)),
                str(int(worst(wide, "payload")))]) + " |")
        lines.append("")
    (current / "comparison.md").write_text("\n".join(lines), encoding="utf-8")


if __name__ == "__main__":
    compare(Path(sys.argv[1]), Path(sys.argv[2]))
