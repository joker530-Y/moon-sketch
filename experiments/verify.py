"""Reconstruct the digest inputs independently and audit a report CSV."""
import csv
import math
import statistics
import sys
from bisect import bisect_left, bisect_right
from collections import defaultdict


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


def verify(path):
    groups = defaultdict(list)
    with open(path, encoding="utf-8") as csv_file:
        for row in csv.DictReader(csv_file):
            if row["type"] == "digest":
                groups[int(row["n"]), int(row["seed"]), row["dist"]].append(row)
    if not groups:
        raise ValueError("No digest results")
    checked = 0
    for (n, seed, dist), rows in groups.items():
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
            for field, result in metrics.items():
                if not math.isclose(float(row[field]), result, rel_tol=1e-9, abs_tol=1e-10):
                    raise ValueError((n, seed, dist, q, field, row[field], result))
            checked += 1
    print(f"Verified {checked} quantile rows across {len(groups)} datasets")


if __name__ == "__main__":
    verify(sys.argv[1])
