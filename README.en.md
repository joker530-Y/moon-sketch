# moon-sketch

[中文](./README.md) · [CI](https://github.com/joker530-Y/moon-sketch/actions/workflows/ci.yml) · [Apache-2.0](./LICENSE)

A pure MoonBit library for approximate membership, distinct counts, frequency estimation and latency quantiles. It uses only the MoonBit standard library. CI covers Wasm, Wasm-GC, JavaScript and Native on Ubuntu.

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

Create an `app/` directory next to the cloned `moon-sketch/` directory. Put these three files in it. Once the module is published under this name on [Mooncakes](https://mooncakes.io/), you can instead run `moon add joker530-y/moon-sketch` in your own module and import the packages you need.

**`app/moon.mod`**

```moonbit
name = "example/analytics"
import {
  "joker530-y/moon-sketch@0.1.0",
}
```

**`app/moon.pkg`**

```moonbit
import {
  "joker530-y/moon-sketch/bloom",
  "joker530-y/moon-sketch/cms",
  "joker530-y/moon-sketch/cuckoo",
  "joker530-y/moon-sketch/hll",
  "joker530-y/moon-sketch/tdigest",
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

## Snapshots

Each sketch supports `to_bytes()` and `Type::from_bytes(data)`. For JSON transport use `to_json()` and `Type::from_json(value)` as shown above. The JSON object stores the versioned binary snapshot in a Base64 string under `base64`. This preserves 64-bit counters across JavaScript boundaries. Invalid envelopes or incompatible binary headers raise `SerializationError`. There is no checksum.

### Migration and update semantics

Upgrade readers before writers. The JSON envelope preserves the binary version. Old readers reject v2. Bloom, Cuckoo and HLL remain at v1.

- New CMS instances use MCMS v2 with a distinct deterministic seed per row. The sizing formulas do not prove independence. Restored v1 instances keep double hashing for reads, updates, merges and writes. Mixed versions cannot merge. Replay source events to migrate.
- Standard and conservative adds saturate each counter and the total at the UInt64 maximum. For atomic rejection use `add_checked_bytes` or `add_checked_string`, optionally with `conservative=true`. Checked updates and merges raise `InvalidParameter` before writing on overflow. HeavyHitter ignores zero weights, keeps incumbents on ties and returns a detached copy from `sketch()`. Use `clear()` on the tracker to reset it.
- Integer weights represent repetitions. Before lossy compression, up to compression distinct values use type 7 quantiles and mid-rank CDFs. Fractional weights or compressed inputs use centroid interpolation. MTDG v2 preserves exact histograms and retained point masses. Plain centroids retain v1 encoding and legacy snapshots keep their original mid-rank interpolation. Original frequencies cannot be recovered from v1.
- The logical centroid size includes two doubles and a one-byte point flag. Plain v1 snapshots omit that flag and can be smaller than the logical payload.

## Read the benchmark

The [benchmark](./cmd/bench/main.mbt) compares filters and HLL with a set of 10,000 UInt64 keys, CMS with a dense frequency array, and four merged t-digests with 100,000 sorted Pareto samples. The two filters report false positives over 100,000 absent keys. Other rows report absolute relative error. Byte counts exclude allocator overhead, spare capacity and temporary buffers.

On the reference workload, the merged digest used 1,887 bytes of centroid data versus 800,000 bytes of sorted values. P99 relative error was 0.085%. The CMS sum over all keys overestimated the total by 112.83% at width 1,024 and 8.29% at width 4,096. Both widths recovered the hottest key count exactly. These results depend on the workload. See the [full measurements](./README.md#精度与存储基准).

## Million-event study

The [comparison with the original baseline](experiments/optimized/comparison.md) and [results](experiments/optimized/results.md) cover 10k, 100k and 1M events. See the [method](experiments/README.md), [timing and memory data](experiments/optimized/performance.csv) and [accuracy data](experiments/optimized/accuracy.csv). Run from the repository root with Node.js 22.7+ and Python 3.10+.

```bash
moon build cmd/study --target js --release
node experiments/run.mjs _build/study
node experiments/report.mjs _build/study _build/study/report
python3 experiments/verify.py _build/study/report/accuracy.csv
```

Four paired JS Release trials on Windows x64 with Node.js 26.13.1 alternated the order of the two builds. At one million events, median insert throughput ratios were 2.57× for Bloom, 1.76× for HLL, 1.47× for default CMS and 1.00× for t-digest. Bloom median process peak RSS fell from 162.9 to 112.9 MiB, including runtime overhead.

Python independently checks 675 quantile rows across 45 datasets. Preserving observations around large gaps reduced the largest observed million-event bimodal P90 relative error from 4677.35% to 0.0004%. Gap detection is heuristic. Pareto P99.9 maximum relative error stayed at 1.68%.

### CMS for high-cardinality streams

With `@cms.CountMinSketch::new(65536, 4, compact=true)`, the same 512 KiB base counter budget supports four times the default-layout baseline width of 16384. Median summed excess divided by event count fell from 154.09% to 7.93% on uniform input and from 13.57% to 0.45% on Zipf input. Only widening the table reduces collisions.

Compact cells spill to a separate UInt64 map at 65535, which costs extra memory. Snapshots retain full counts and grow roughly fourfold at this width. Pass `compact=true` again to `from_bytes` or `from_json` to restore compact storage. The default layout still uses UInt64 cells.

## License

[Apache License 2.0](./LICENSE)
