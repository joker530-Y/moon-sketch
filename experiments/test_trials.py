"""Smoke checks for the performance harness and paired statistics."""
import json
import subprocess
import unittest


class TrialTest(unittest.TestCase):
    def test_allocation_counter(self):
        result = json.loads(subprocess.check_output([
            "node", "--expose-gc", "experiments/perf.mjs", "digest", "10000", "1"
        ]))
        self.assertGreater(result["allocatedBytes"], 0)

    def test_require_ten_complete_pairs(self):
        from trials import summarize
        with self.assertRaises(ValueError):
            summarize([])

    def test_constant_ratio_interval(self):
        from trials import interval
        self.assertEqual(interval([2.0] * 10), (2.0, 2.0, 2.0))


if __name__ == "__main__":
    unittest.main()
