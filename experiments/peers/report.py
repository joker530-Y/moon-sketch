"""Validate the full measurement grid before publishing any summaries."""

import csv
import sys
from itertools import product
from math import isclose, isfinite
from pathlib import Path
from statistics import median

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from trials import interval

NAMES = ("ours", "frequency", "distinct", "kit")
BACKENDS = ("native", "js")
ALGOS = ("cms", "hll", "quantile")
SEEDS = ("17", "43", "97")
WIRES = {
    "ours": ALGOS,
    "frequency": ("cms",),
    "distinct": ("hll", "quantile"),
    "kit": (),
}


def load(name, keys):
    with (HERE / "results" / (name + ".csv")).open() as f:
        rows = list(csv.DictReader(f))
    data = {tuple(row[k] for k in keys.split()): row for row in rows}
    assert len(data) == len(rows), name
    return data


def summarize(prefix):
    runs = load(prefix + "runs", "target algo n name skew seed")
    mem = load(prefix + "memory", "target algo name seed")
    parts = [
        (a, n, p)
        for a, n, p in product(ALGOS, ["10000", "1000000"], NAMES)
        if (n == "1000000" and (a, p) != ("quantile", "kit"))
        or (not prefix and n == "10000" and a == "quantile")
    ]
    assert set(runs) == {
        (t, a, n, p, k, s)
        for a, n, p in parts
        for t, k, s in product(BACKENDS, "01", SEEDS)
    }
    assert set(mem) == set(
        product(BACKENDS, ("cms",) if prefix else ALGOS, NAMES, SEEDS)
    )
    for (t, a, n, p, k, s), r in runs.items():
        assert r["roundtrip"] == ("True" if a in WIRES[p] else "")
        assert all(float(r[key]) > 0 for key in ["peak_kib", "read_us", "write_us"])
        if a == "cms":
            assert float(r["extra"]) == 0
        for field in ["mean", "worst", "extra"]:
            x = float(r[field])
            assert isfinite(x) and isclose(
                x, float(runs["native", a, n, p, k, s][field]), abs_tol=1e-9
            )
    assert all(float(r["bytes"]) > 0 for r in mem.values())
    quantiles = load(prefix + "quantiles", "n name skew seed p")
    expected = {
        (n, p, k, s, q)
        for a, n, p in parts
        if a == "quantile"
        for k, s, q in product("01", SEEDS, ["50", "90", "95", "99"])
    }
    assert set(quantiles) == expected
    for _, a, n, p, k, s in runs:
        if a != "quantile":
            continue
        points = [quantiles[n, p, k, s, q] for q in ("50", "90", "95", "99")]
        errs = [abs(float(r["estimate"]) / float(r["exact"]) - 1) for r in points]
        row = runs["native", a, n, p, k, s]
        for metric, value in [
            ("mean", sum(errs) / 4),
            ("worst", max(errs)),
            ("extra", errs[1]),
        ]:
            assert isclose(value, float(row[metric]), abs_tol=1e-12)
    out = [
        "## " + ("补充实验" if prefix else "主实验"),
        "",
        "| 算法 | n | 项目 | 误差 A | 误差 B | Native 写 / 查 | JS 写 / 查 | Native / JS 留存 B | Native / JS 峰值 MiB |",
        "|---|---:|---|---:|---:|---:|---:|---:|---:|",
    ]
    for a, n, p in parts:
        fields = [a, n, p]
        for k in "01":
            e = median(float(runs["native", a, n, p, k, s]["mean"]) for s in SEEDS)
            fields.append(f"{e:.3f}" if a == "cms" else f"{100 * e:.4f}%")
        peaks = []
        retained = []
        for t in BACKENDS:
            rows = [runs[t, a, n, p, k, s] for k, s in product("01", SEEDS)]
            w = median(int(n) / float(r["write_us"]) for r in rows)
            q = median(int(r["queries"]) / float(r["read_us"]) for r in rows)
            fields.append(f"{w:.3f} / {q:.4f}")
            peaks.append(f"{median(int(r['peak_kib']) for r in rows) / 1024:.2f}")
            if (t, a, p, "17") in mem and (a != "quantile" or n == "10000"):
                retained.append(
                    str(round(median(float(mem[t, a, p, s]["bytes"]) for s in SEEDS)))
                )
        fields += [" / ".join(retained) or "—", " / ".join(peaks)]
        out.append("| " + " | ".join(fields) + " |")
    return out + [""]


def check_wire():
    pairs = load("compat", "writer reader algo src dst")
    expected = {}
    for a, src in product(ALGOS, BACKENDS):
        dst = "native" if src == "js" else "js"
        for w, r in [
            ("ours", "ours"),
            ("release", "ours"),
            ("ours", "release"),
            ("frequency", "frequency"),
            ("previous", "distinct"),
            ("distinct", "previous"),
            ("distinct", "distinct"),
        ]:
            if a in WIRES[{"release": "ours", "previous": "distinct"}.get(w, w)]:
                expected[w, r, a, src, dst] = (
                    "REJECT"
                    if a == "quantile" and r in ["release", "previous"]
                    else "0.0"
                )
    assert {k: v["max_delta"] for k, v in pairs.items()} == expected


def mixed():
    data = load("mixed", "trial version batch")
    out = [
        "## 混合读写",
        "",
        "| 每次查询前写入数 | P3.1 / 0.1.0 | 插入原型 / P3.1 |",
        "|---:|---:|---:|",
    ]
    assert len(data) == 108
    for batch in ["1", "8", "64"]:
        cells = [batch]
        for old, new in [("release", "p31"), ("p31", "insert")]:
            ratios = []
            for i in range(12):
                a, b = [data[str(i), v, batch] for v in (old, new)]
                assert all(a[f] == b[f] for f in ["length", "checksum", "payload"])
                ratios.append(float(a["ms"]) / float(b["ms"]))
            cells.append("{:.3f}× [{:.3f}, {:.3f}]".format(*interval(ratios)))
        out.append("| " + " | ".join(cells) + " |")
    return out


if __name__ == "__main__":
    check_wire()
    lines = [
        "# P3.2 实测汇总",
        "",
        "[实验方法与限制](README.md) · 吞吐量单位为百万次/秒，留存按每个含一万条输入的实例计，峰值为全进程。CMS 误差是每键平均绝对计数差，其他误差为相对值。",
        "",
    ]
    lines += summarize("") + summarize("alt_") + mixed()
    (HERE / "tables.md").write_text(
        "\n".join(lines) + "\n", encoding="utf8", newline="\n"
    )
