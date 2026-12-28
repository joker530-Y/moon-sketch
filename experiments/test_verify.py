"""Reject incorrect published metrics even if quantile inputs still agree."""
import csv
import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from verify import verify


class ReportTest(unittest.TestCase):
    def test_corrupt_metrics(self):
        root = Path(__file__).parent
        rows = json.loads(subprocess.check_output([
            "node", str(root / "accuracy.mjs"), "10000", "17"
        ]))
        fields = list(dict.fromkeys(key for row in rows for key in row))
        self.assertEqual(len(rows), 82)
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / "accuracy.csv"
            for key in ("cdfError", "excessRatio", "precisionAt10", "topKeys"):
                with self.subTest(field=key):
                    row = next(r for r in rows if r["type"] == (
                        "digest" if key == "cdfError" else "frequency"))
                    old = row.get(key)
                    row[key] = "12345"
                    with path.open("w", encoding="utf-8", newline="") as out:
                        writer = csv.DictWriter(out, fieldnames=fields)
                        writer.writeheader()
                        writer.writerows(rows)
                    with self.assertRaises(ValueError):
                        verify(path)
                    row[key] = old


if __name__ == "__main__":
    unittest.main()
