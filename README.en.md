# moon-sketch

**[Live demo in Chinese](https://joker530-y.github.io/moon-sketch/)** · [Replay gateway requests](https://joker530-y.github.io/moon-sketch/#gateway) · [Compare P90 over one million samples](https://joker530-y.github.io/moon-sketch/#p90)

Runs in your browser without installation. Use the arrow keys or the buttons at the bottom to navigate.

[Review evidence](https://github.com/joker530-Y/moon-sketch/blob/main/QUARTERLY.md) · [Contributing](https://github.com/joker530-Y/moon-sketch/blob/main/CONTRIBUTING.md) · [Changes](https://github.com/joker530-Y/moon-sketch/blob/main/CHANGELOG.md) · [Sources and licensing](https://github.com/joker530-Y/moon-sketch/blob/main/REFERENCES.md) · [Registry checks](https://github.com/joker530-Y/moon-sketch/blob/main/.github/workflows/registry.yml)

[Mooncakes 0.2.0](https://mooncakes.io/docs/joker530-Y/moon-sketch) · [中文](./README.md) · [CI](https://github.com/joker530-Y/moon-sketch/actions/workflows/ci.yml) · [Apache-2.0](./LICENSE)

A pure MoonBit library for approximate membership, distinct counts, frequency estimation and latency quantiles. It uses only the MoonBit standard library. CI covers Wasm, Wasm-GC, JavaScript and Native on Ubuntu.

## Install

**Version 0.2.0 is available on Mooncakes.** Install it directly in an existing module. See the [release record and checksum](https://github.com/joker530-Y/moon-sketch/blob/main/RELEASE.md).

Upgrade all readers before writing compressed snapshots with 0.2.0. Version 0.1.0 cannot read v4. For mixed readers and writers, keep an immutable old checkpoint and ordered events. [Cutover and rollback](https://github.com/joker530-Y/moon-sketch/blob/main/MIGRATION.md).

Keep the uppercase `Y` in the publisher name.

```bash
moon add joker530-Y/moon-sketch@0.2.0
```

Import the packages you need in `moon.pkg`, for example `"joker530-Y/moon-sketch/tdigest"`. The version belongs in `moon.mod` only. The registry check pins the version and SHA-256. The published 0.2.0 archive passed consumer checks on all four backends, including the JS gateway and JSONL replay.

## Run from source

Tested with MoonBit 0.1.20261218. Native builds require a compatible C compiler.

```bash
git clone https://github.com/joker530-Y/moon-sketch.git
cd moon-sketch
moon check --deny-warn
moon test
moon run cmd/demo
moon run cmd/bench --target wasm --release
```

The demo processes 20,000 requests across two shards. The benchmark writes CSV. Replace `wasm` with `wasm-gc`, `js` or `native` to compare backends.

## Choose a sketch

| Package and constructor | Use case | Important behavior |
| --- | --- | --- |
| [BloomFilter::new(n, p)](./bloom/pkg.generated.mbti) | Check whether a key may be present | Set n to expected cardinality and p to a false positive rate in (0, 1). Merge only matching bit and probe counts. |
| [CuckooFilter::new(capacity)](./cuckoo/pkg.generated.mbti) | Track membership with deletion | Check the insertion result. Only delete keys known to have been inserted and still present. A fingerprint collision can remove another key. |
| [HyperLogLog::new(p)](./hll/pkg.generated.mbti) | Estimate distinct users | Choose p from 4 to 16. Registers use 2^p bytes. Merge sketches of equal precision. |
| [CountMinSketch::new(width, depth)](./cms/pkg.generated.mbti) | Estimate key frequencies | Merge equal dimensions and hash versions. Use `total_count()` for the stream total. Summing estimates counts collisions repeatedly. |
| [HeavyHitter::new(k, width, depth)](./cms/pkg.generated.mbti) | Track popular keys | `top_k()` returns candidates in descending order. The underlying sketch snapshot excludes the candidate list. |
| [TDigest::new(compression=100.0)](./tdigest/pkg.generated.mbti) | Estimate latency percentiles | Supply finite samples with positive weights. Compression must be at least 10. Empty queries raise `EmptyDigest`. |

Bloom and HLL merges are idempotent. Replaying a CMS or t-digest snapshot adds its mass again. Merge order can affect t-digest output. The [hash package](./hash/pkg.generated.mbti) provides deterministic hashing and little-endian codecs.

## Use a local checkout

Create an `app/` directory next to the cloned `moon-sketch/` directory. Put these three files in it. For a registry install, use the command above and the same package imports and main function. Skip the workspace setup.

**`app/moon.mod`**

```moonbit
name = "example/analytics"
import {
  "joker530-Y/moon-sketch@0.2.0",
}
```

**`app/moon.pkg`**

```moonbit
import {
  "joker530-Y/moon-sketch/bloom",
  "joker530-Y/moon-sketch/cms",
  "joker530-Y/moon-sketch/cuckoo",
  "joker530-Y/moon-sketch/hll",
  "joker530-Y/moon-sketch/tdigest",
  "moonbitlang/core/json",
}

pkgtype(kind: "executable")
```

**`app/main.mbt`**

```moonbit
fn analyze() -> Unit raise {
  let seen = @bloom.BloomFilter::new(10000, 0.01)
  seen.add_string("user:42")
  assert_true(seen.contains_string("user:42"))
  let sessions = @cuckoo.CuckooFilter::new(1024)
  assert_true(sessions.insert_string("session:7"))
  assert_true(sessions.delete_string("session:7"))
  let a = @hll.HyperLogLog::new(12)
  let b = @hll.HyperLogLog::new(12)
  a.add_string("user:1")
  b.add_string("user:2")
  a.merge(b)
  println(a.count())
  let hot = @cms.HeavyHitter::new(5, 256, 4)
  hot.observe("/chat", count=3UL)
  let (key, count) = hot.top_k()[0]
  println("\{key} \{count}")
  let latency = @tdigest.TDigest::new()
  for ms in [12.0, 16.0, 35.0, 120.0] {
    latency.add(ms)
  }
  let text = latency.to_json().stringify()
  let restored = @tdigest.TDigest::from_json(@json.parse(text))
  println(restored.quantile(0.99))
}

fn main {
  analyze() catch { e => abort(e.to_string()) }
}
```

Run these commands from the parent of both directories. For an existing workspace, use `moon work use app moon-sketch` instead of initializing a new one.

```bash
moon work init app moon-sketch
cd app
moon check --deny-warn
moon run .
```

Expected output shows estimated unique users, the most frequent endpoint and the restored P99 in milliseconds.

```text
2.0004884402538363
/chat 3
117.44999999999997
```

## Packaged consumer and HTTP gateway

From the GitHub checkout, use Git, Python 3.10+ and Node.js 22.7+ to run the independent consumers. The library itself only needs the MoonBit standard library.

```bash
python3 tools/check_consumer.py
python3 tools/check_consumer.py --target wasm
python3 tools/check_consumer.py --stdin < examples/gateway/sample.jsonl
```

The default check builds a ZIP with `moon package`, validates its contents, unpacks it outside the repository and runs the README example. On JS it also sends 200 requests to a loopback HTTP service and checks the window metrics. The ZIP omits development commands, experiments, tools and examples.

For a single window, feed one JSON object per line with a normalized route template, anonymous visitor ID, integer HTTP status and nonnegative duration in milliseconds. See the [gateway example](https://github.com/joker530-Y/moon-sketch/blob/main/examples/gateway/README.md). The report includes exact request, 5xx, over-250-ms and rejected counts, plus estimated visitor count, top routes, P95 and P99. No raw URLs or personal identifiers should enter the stream.

Run `python3 tools/check_consumer.py --registry` to exercise `moon add` without a workspace override. This runs both the installed README and the repository example and compares seven public interfaces.

## Snapshots

Each sketch supports `to_bytes()` and `Type::from_bytes(data)`. For JSON transport use `to_json()` and `Type::from_json(value)` as shown above. The JSON object stores the versioned binary snapshot in a Base64 string under `base64`. This preserves 64-bit counters across JavaScript boundaries. Invalid envelopes or incompatible binary headers raise `SerializationError`. There is no checksum.

### Migration and update semantics

Upgrade readers before writers. The JSON envelope preserves the binary version. Readers limited to v1 reject v2. P2.2.1 and earlier cannot read MTDG v3. Bloom, Cuckoo and HLL remain at v1.

- New CMS instances use MCMS v2 with a distinct deterministic seed per row. The sizing formulas do not prove independence. Restored v1 instances keep double hashing for reads, updates, merges and writes. Mixed versions cannot merge. Replay source events to migrate.
- Standard and conservative adds saturate each counter and the total at the UInt64 maximum. For atomic rejection use `add_checked_bytes` or `add_checked_string`, optionally with `conservative=true`. Checked updates and merges raise `InvalidParameter` before writing on overflow. HeavyHitter ignores zero weights, keeps incumbents on ties and returns a detached copy from `sketch()`. Use `clear()` on the tracker to reset it.
- Integer weights represent repetitions. Before lossy compression, up to compression distinct values use type 7 quantiles and mid-rank CDFs. Fractional weights or compressed inputs use centroid interpolation. Adds and merges reject overflow or a positive operand lost entirely to rounding before any mutation.
- MTDG v1/v2 cannot identify the originating interpolation policy. Compressed legacy summaries default to P2.2 mid-ranks. For known P2.2.1 snapshots pass `p221_gaps=true` to `from_bytes` or `from_json` on every read. Read-only round trips preserve the original bytes. Adding, merging nonempty input or clearing switches to the new policy. Exact histograms still use v2. Version 0.2.0 writes compressed summaries as v4 with the v2 flag layout. Restored v3 summaries retain the 0.1.0 gap policy with a numerical fix for tiny weights. **Upgrade every reader first. Version 0.1.0 cannot read v4.** Old centroids cannot recover discarded observations.
- The logical centroid size includes two doubles and a one-byte point flag. Plain v1 snapshots omit that flag and can be smaller than the logical payload.

## Read the benchmark

[Isolated JS trials](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/isolated/README.md) used 324 fresh Node processes on Windows. Paired median throughput relative to 0.1.0 was 1.943×, 1.279× and 1.055× for P99 after every 1, 8 and 64 writes. The last result remains sensitive to launch order.

[Development follow-up vs P3.2.1](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/followup/README.md) measures JS mixed workloads, CMS and HLL. The 0.2.0 API `@hash.hash_string_words` returns the low and high UInt32 words of the existing string hash, in that order.

[Development measurements vs P3.2](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/tuning/README.md) show 1.507× CMS and 1.481× HLL paired JS write throughput on ASCII keys. Retained heap per digest fell about 10% at 10,000 observations. Querying after each write improved, but querying every eighth write was slower than 0.1.0 on Windows JS.

[Four MoonBit projects compared](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/peers/README.md) covers CMS, HLL and quantiles on Native and JS. With equal CMS dimensions the four implementations showed similar mean count errors. This development build had the highest Native CMS write throughput, while Kit and Frequency wrote faster on JS. See the report for workload limits, memory measurements and snapshot compatibility.

[Development build versus Mooncakes 0.1.0](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/robust/results.md) covers tiny weights, contaminated bimodal streams, dominant ties, Bloom false positives and throughput. These fixes are absent from 0.1.0.

The [benchmark](https://github.com/joker530-Y/moon-sketch/blob/main/cmd/bench/main.mbt) compares filters and HLL with a set of 10,000 UInt64 keys, CMS with a dense frequency array, and four merged t-digests with 100,000 sorted Pareto samples. The two filters report false positives over 100,000 absent keys. Other rows report absolute relative error. Byte counts exclude allocator overhead, spare capacity and temporary buffers.

On the reference workload, the merged digest used 1,887 bytes of centroid data versus 800,000 bytes of sorted values. P99 relative error was 0.085%. The CMS sum over all keys overestimated the total by 112.83% at width 1,024 and 8.29% at width 4,096. Both widths recovered the hottest key count exactly. These results depend on the workload. See the [full measurements](./README.md#精度与存储基准).

## Million-event study

The [P2.2.2 comparison](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/review/comparison.md), [ten paired trials](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/review/trials.md) and [results](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/review/results.md) cover accuracy and JS performance. See the [method](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/README.md), [raw measurements](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/review/performance.csv) and [accuracy data](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/review/accuracy.csv). Run from the repository root with Node.js 22.7+ and Python 3.10+.

```bash
moon build cmd/study --target js --release
node experiments/run.mjs _build/study
node experiments/report.mjs _build/study _build/study/report
python3 experiments/verify.py _build/study/report/accuracy.csv
```

With a single extreme outlier in a million-event bimodal stream, P90 changed from 386.410 to 10.89978 against an exact 10.90000. When the low mode contained exactly 90% of the data, the maximum absolute error with integer weights fell from 891 to 0.00000666 across four orders. The gap heuristic can still miss overlapping modes or multiple extreme outliers.

Python independently verifies 675 quantile and CDF error rows and 54 CMS and Top-K rows. The largest observed million-event Pareto P99.9 relative error fell from 1.68% to 0.65%. See the [earlier study](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/optimized/comparison.md) for the previous storage and hashing optimizations.

### Repeated t-digest queries

[Ten matched JS Release trials](https://github.com/joker530-Y/moon-sketch/blob/main/experiments/queries/results.md) against P2.2.2 measured median throughput ratios of 2.61× for quantiles and 1.73× for CDF on a million-event Pareto stream. Alternating one write with one P99 query measured 1.00× at one million and 0.96× at 100k.

Compressed summaries with at least 16 centroids build separate prefix indexes on the second query of each kind. Legacy quantiles and exact histograms retain their original scans. Successful adds, nonempty merges and clears invalidate indexes. Snapshots omit them. Use `query_index_bytes()` for logical index bytes in addition to the centroid payload reported by `memory_bytes()`. The million-event sample used 920 bytes per index.

### CMS for high-cardinality streams

With `@cms.CountMinSketch::new(65536, 4, compact=true)`, the same 512 KiB base counter budget supports four times the default-layout baseline width of 16384. Median summed excess divided by event count fell from 154.09% to 7.93% on uniform input and from 13.57% to 0.45% on Zipf input. Only widening the table reduces collisions.

Use `memory_bytes64()` for exact CMS payload size. The legacy Int32 accessor caps at 2147483647. Compact cells spill to a separate UInt64 map at 65535, which costs extra memory. Snapshots retain full counts and grow roughly fourfold at this width. Pass `compact=true` again to `from_bytes` or `from_json` to restore compact storage. The default layout still uses UInt64 cells.

## License

[Apache License 2.0](./LICENSE)
