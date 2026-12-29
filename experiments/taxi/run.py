"""Run from the repository root after site/build.py."""
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import urllib.request

import duckdb

URL = "https://d37ci6vzurychx.cloudfront.net/trip-data/yellow_tripdata_2024-01.parquet"
SHA = "c4d59da7bbc8abaeeeb1727947ee93d9891a71acb42854bd80db1571b2030510"
source = Path("_build/tlc.parquet")
if not source.exists():
    urllib.request.urlretrieve(URL, source)
if hashlib.sha256(source.read_bytes()).hexdigest() != SHA:
    sys.exit("Unexpected TLC file. Check source revision before running.")

db = duckdb.connect(config={"threads": 1})
db.execute("""
    CREATE TABLE trips AS
    SELECT file_row_number AS seq, PULocationID || '-' || DOLocationID AS route,
           date_diff('second', tpep_pickup_datetime, tpep_dropoff_datetime) AS seconds
    FROM read_parquet('_build/tlc.parquet', file_row_number = true)
    WHERE tpep_pickup_datetime >= '2024-01-01' AND tpep_pickup_datetime < '2024-02-01'
      AND PULocationID BETWEEN 1 AND 263 AND DOLocationID BETWEEN 1 AND 263
      AND seconds BETWEEN 1 AND 86400
""")
total = db.execute("SELECT count(*) FROM '_build/tlc.parquet'").fetchone()[0]
rows, p99 = db.execute("SELECT count(*), quantile_cont(seconds, 0.99) FROM trips").fetchone()
counts = db.execute("""
    SELECT route, count(*) AS n FROM trips GROUP BY route ORDER BY n DESC, route
""").fetchall()
with tempfile.TemporaryDirectory(dir="_build") as tmp:
    keys = Path(tmp) / "counts.json"
    keys.write_text(json.dumps(counts), encoding="ascii")
    stream = Path(tmp) / "stream.csv"
    db.execute("COPY (SELECT route, seconds FROM trips ORDER BY seq) TO ? (HEADER false)",
               [str(stream)])
    with stream.open("rb") as data:
        out = subprocess.check_output(["node", "experiments/taxi/replay.mjs", str(keys)],
                                      stdin=data)
observed = json.loads(out)
if observed["rows"] != rows or sum(n for _, n in counts) != rows:
    sys.exit("Row count mismatch")
# Compact exact baselines for the same queries, excluding framing and metadata.
# One u32 per route ID pair, one more for its count, one per trip duration.
packed = dict(routes=4 * len(counts), frequencies=8 * len(counts), seconds=4 * rows)
report = dict(packed_exact_bytes=packed, sha256=SHA,
              source_rows=total, exact_routes=len(counts),
              exact_p99_seconds=p99, **observed)
print(json.dumps(report, indent=2))
if "--check" in sys.argv and report != json.loads(Path(__file__).with_name("result.json").read_text()):
    sys.exit("Replay differs from committed results")
