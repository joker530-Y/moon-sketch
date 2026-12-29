"""Validate balanced isolated runs, then compare with the shared-VM trials."""
import csv
import math
import sys
from itertools import permutations
from pathlib import Path
from statistics import median

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
from trials import interval

orders = list(permutations(["base", "current", "release"]))


def load(file, trials, isolated):
    with file.open() as f:
        rows = list(csv.DictReader(f))
    assert len(rows) == trials * 9
    pairs = {}
    for row in rows:
        t, b = int(row["trial"]), int(row["batch"])
        group = pairs.setdefault((t, b), {})
        name = row["version"]
        assert name not in group and int(row["length"]) == 32768
        assert 0 < float(row["ms"]) < math.inf and math.isfinite(float(row["checksum"]))
        if isolated:
            assert int(row["slot"]) == ([1, 8, 64].index(b) - t // 6) % 3
            assert orders[t % 6][int(row["position"])] == name
        group[name] = row
    for batch in [1, 8, 64]:
        checks = set()
        for t in range(trials):
            group = pairs[t, batch]
            assert set(group) == set(orders[0])
            checks.update((r["checksum"], r["payload"]) for r in group.values())
        assert len(checks) == 1
    return pairs


old = load(HERE.parent / "followup/release.csv", 12, False)
new = load(HERE / "runs.csv", 36, True)


def ratio(rows, t, batch, ref):
    p = rows[t, batch]
    return float(p[ref]["ms"]) / float(p["current"]["ms"])


for ref in ["base", "release"]:
    for b in [1, 8, 64]:
        for t in range(36):
            for field in ["checksum", "payload"]:
                assert new[t, b][ref][field] == old[t % 12, b][ref][field]
        prior = median(ratio(old, t, b, ref) for t in range(12))
        values = [ratio(new, t, b, ref) for t in range(36)]
        mid, low, high = interval(values)
        groups = [median(v for t, v in enumerate(values)
                         if int(new[t, b]["current"]["position"]) == pos)
                  for pos in range(3)]
        speed = [median(32.768 / float(new[t, b][name]["ms"]) for t in range(36))
                 for name in (ref, "current")]
        print(f"| {ref} | {b} | {prior:.3f} | {speed[0]:.4f} → {speed[1]:.4f} | "
              f"{mid:.3f} | {low:.3f}–{high:.3f} | {sum(x > 1 for x in values)}/36 | "
              + " / ".join(f"{g:.3f}" for g in groups) + " |")
