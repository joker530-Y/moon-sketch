"""Replay raw inputs independently and audit a study CSV. Use --legacy for old quantile-only reports."""
import csv
import math
import statistics
import sys
from bisect import bisect_left, bisect_right
from collections import Counter, defaultdict


def uniforms(seed):
    x = seed
    while True:
        x ^= (x << 13) & 0xFFFFFFFF
        x ^= x >> 17
        x ^= (x << 5) & 0xFFFFFFFF
        yield (x + 0.5) / 2**32


def samples(n, seed, dist):
    stream = uniforms(seed)
    for _ in range(n):
        u = next(stream)
        if dist == "uniform":
            yield 1 + 99 * u
        elif dist == "pareto":
            yield 10 / math.sqrt(u)
        elif dist == "lognormal":
            z = math.sqrt(-2 * math.log(u)) * math.cos(math.tau * next(stream))
            yield math.exp(3 + z)
        elif dist == "bimodal":
            yield u + (10 if u < 0.9 else 1000)
        elif dist == "ties":
            yield 10 if u < 0.99 else 1000
        else:
            raise ValueError(dist)


# Independent MCMS v2 model, using Python integers and plain tables.
MASK = 2**64 - 1


def mix(x):
    z = (x + 0x9E3779B97F4A7C15) & MASK
    z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK
    z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK
    return z ^ (z >> 31)


def columns(key):
    data = str(key).encode("ascii")
    for row in range(4):
        h = 0xCBF29CE484222325 ^ mix(0x243F6A8885A308D3 + row)
        for byte in data:
            h = ((h ^ byte) * 0x100000001B3) & MASK
        yield mix(h ^ len(data))


def check_metrics(row, expected):
    for name, value in expected.items():
        if not math.isclose(float(row[name]), value, rel_tol=1e-9, abs_tol=1e-10):
            raise ValueError((row["n"], row["seed"], row["dist"], name, row[name], value))


def check_frequency(n, seed, dist, rows, positions):
    domain = min(100000, n // 2)
    stream = uniforms(seed)
    if dist == "zipf":
        cumulative = []
        mass = 0
        for k in range(1, domain + 1):
            mass += k ** -1.1
            cumulative.append(mass)
        keys = [bisect_left(cumulative, next(stream) * mass) for _ in range(n)]
    elif dist == "uniform":
        keys = [int(next(stream) * domain) for _ in range(n)]
    else:
        raise ValueError(dist)
    counts = Counter(keys)
    exact = sorted(counts, key=lambda k: (-counts[k], k))[:10]
    threshold = counts[exact[-1]]
    variants = {r["variant"]: r for r in rows}
    if len(rows) != 3 or set(variants) != {"cms", "packed", "wide"}:
        raise ValueError("missing or duplicate CMS variant")
    for width, layouts in [(16384, ["cms", "packed"]), (65536, ["wide"])]:
        indices = positions[width]
        table = [0] * (4 * width)
        for key in keys:
            a, b, c, d = indices[key]
            level = 1 + min(table[a], table[b], table[c], table[d])
            for idx in (a, b, c, d):
                if table[idx] < level:
                    table[idx] = level
        deltas = [min(table[i] for i in indices[k]) - v for k, v in counts.items()]
        spills = sum(v >= 65535 for v in table)
        for layout in layouts:
            row = variants[layout]
            top = [int(k) for k in row["topKeys"].split("|")]
            if len(top) != 10 or len(set(top)) != 10 or not set(top) <= counts.keys():
                raise ValueError("invalid Top-10 keys")
            estimates = [min(table[i] for i in indices[k]) for k in top]
            if estimates != sorted(estimates, reverse=True):
                raise ValueError("Top-10 keys out of estimated order")
            hits = len(set(exact).intersection(top)) / 10
            check_metrics(row, {
                "keys": len(counts), "threshold": threshold, "excessRatio": sum(deltas) / n,
                "worst": max(deltas), "precisionAt10": hits, "recallAt10": hits,
                "tieAwareHits": sum(counts[k] >= threshold for k in top) / 10,
                "payload": width * 32 if layout == "cms" else width * 8 + 12 * spills,
            })


def verify(path, legacy=False, digest_only=False):
    freq = defaultdict(list)
    groups = defaultdict(list)
    with open(path, encoding="utf-8") as csv_file:
        for row in csv.DictReader(csv_file):
            if row["type"] == "frequency" and not legacy:
                freq[int(row["n"]), int(row["seed"]), row["dist"]].append(row)
            if row["type"] == "digest":
                groups[int(row["n"]), int(row["seed"]), row["dist"]].append(row)
    if not groups:
        raise ValueError("No digest results")
    checked = 0
    for (n, seed, dist), rows in groups.items():
        configs = {(1, "random"), (4, "random")}
        if dist == "pareto":
            configs.update({(2, "random"), (8, "random"), (16, "random"), (1, "asc"), (1, "desc")})
        expected_rows = {(k, order, q) for k, order in configs for q in (.5, .9, .95, .99, .999)}
        actual = {(int(r["shards"]), r["order"], float(r["q"])) for r in rows}
        if actual != expected_rows or len(rows) != len(actual):
            raise ValueError(("duplicate or missing quantile", n, seed, dist))
        values = sorted(samples(n, seed, dist))
        reference = statistics.quantiles(values, n=1000, method="inclusive")
        for row in rows:
            q = float(row["q"])
            expected = reference[round(q * 1000) - 1]
            estimate = float(row["estimate"])
            low = bisect_left(values, estimate) / n
            high = bisect_right(values, estimate) / n
            metrics = {
                "exact": expected,
                "rankError": max(0, low - q, q - high),
                "relativeError": abs(estimate / expected - 1),
            }
            if not legacy:
                cdf = float(row.get("cdf") or "nan")
                if not 0 <= cdf <= 1:
                    raise ValueError("invalid CDF")
                # JS evaluated the CDF at the exported double. The Python
                # reference may differ by an ulp at an order statistic.
                x = float(row["exact"])
                mid = (bisect_left(values, x) + bisect_right(values, x)) / (2 * n)
                metrics["cdfError"] = abs(cdf - mid)
            check_metrics(row, metrics)
            checked += 1
    if digest_only:
        if freq or checked != 675 or len(groups) != 45:
            raise ValueError("expected 675 digest-only results")
        print(f"Verified {checked} CDF errors")
    elif not legacy:
        cases = {(n, seed) for n, seed, _ in groups}
        expected = {(n, seed, dist) for n, seed in cases for dist in ("uniform", "zipf")}
        if set(freq) != expected or checked != 75 * len(cases):
            raise ValueError("incomplete accuracy matrix")
        domain = min(100000, max(n for n, _ in cases) // 2)
        positions = {16384: [], 65536: []}
        for k in range(domain):
            hashes = tuple(columns(k))
            for width in positions:
                positions[width].append(tuple(i * width + h % width for i, h in enumerate(hashes)))
        for case, rows in freq.items():
            check_frequency(*case, rows, positions)
        print(f"Verified {checked} CDF errors and {len(freq)*3} CMS/Top-K rows")
    print(f"Verified {checked} quantile rows across {len(groups)} datasets")


if __name__ == "__main__":
    verify(sys.argv[1], legacy="--legacy" in sys.argv)
