// Each row compares logical data payloads. Exclude hash table slack,
// object headers, allocator costs and transient sort buffers on both sides.

///|
fn row(
  name : String,
  metric : String,
  exact : Double,
  estimate : Double,
  error_pct : Double,
  baseline : Int32,
  payload : Int32,
  snapshot : Bytes,
) -> Unit {
  println(
    "\{name},\{metric},\{exact},\{estimate},\{error_pct},\{baseline},\{payload},\{snapshot.length()}",
  )
}

///|
fn key(i : Int32) -> Bytes {
  let buf = @buffer.Buffer(capacity=8)
  @hash.write_u64_le(buf, i.to_uint64())
  buf.to_bytes()
}

///|
fn membership() -> Unit raise {
  let n = 10000
  let probes = 100000
  let exact : @hashset.HashSet[UInt64] = @hashset.HashSet([])
  let b = @bloom.BloomFilter::new(n, 0.01)
  let c = @cuckoo.CuckooFilter::new(n)
  let h = @hll.HyperLogLog::new(12)
  for i in 0..<n {
    exact.insert(i.to_uint64())
    let k = key(i)
    b.add_bytes(k)
    if !c.insert_bytes(k) {
      abort("unexpected full filter")
    }
    h.add_u64(i.to_uint64())
  }
  let mut bf = 0
  let mut cf = 0
  for i in 0..<(n + probes) {
    let k = key(i)
    if exact.contains(i.to_uint64()) {
      if !b.contains_bytes(k) || !c.contains_bytes(k) {
        abort("false negative")
      }
    } else {
      if b.contains_bytes(k) {
        bf += 1
      }
      if c.contains_bytes(k) {
        cf += 1
      }
    }
  }
  let bytes = exact.length() * 8
  row(
    "Bloom",
    "false_positives",
    0.0,
    bf.to_double(),
    100.0 * bf.to_double() / probes.to_double(),
    bytes,
    b.memory_bytes(),
    b.to_bytes(),
  )
  row(
    "Cuckoo",
    "false_positives",
    0.0,
    cf.to_double(),
    100.0 * cf.to_double() / probes.to_double(),
    bytes,
    c.memory_bytes(),
    c.to_bytes(),
  )
  let size = exact.length().to_double()
  row(
    "HLL",
    "distinct",
    size,
    h.count(),
    100.0 * (h.count() / size - 1.0).abs(),
    bytes,
    h.memory_bytes(),
    h.to_bytes(),
  )
}

// Compare all frequencies, including the cold tail. The exact baseline
// is a dense array indexed by key, so it need not store the key itself.

///|
fn frequencies(width : Int32) -> Unit raise {
  let counts = FixedArray::make(10000, 0UL)
  let cms = @cms.CountMinSketch::new(width, 4)
  for i in 0..<counts.length() {
    let weight = (10000 / (i + 1)).to_uint64()
    counts[i] += weight
    cms.add_conservative_bytes(key(i), count=weight)
  }
  let mut total = 0UL
  let mut estimated = 0UL
  for i in 0..<counts.length() {
    let value = cms.estimate_bytes(key(i))
    if value < counts[i] {
      abort("frequency underestimated")
    }
    total += counts[i]
    estimated += value
  }
  if total != cms.total_count() {
    abort("total weight mismatch")
  }
  let name = "CMS-\{width}x4"
  let hot = cms.estimate_bytes(key(0)).to_double()
  let actual = counts[0].to_double()
  row(
    name,
    "hottest_key",
    actual,
    hot,
    100.0 * (hot / actual - 1.0).abs(),
    counts.length() * 8,
    cms.memory_bytes(),
    cms.to_bytes(),
  )
  row(
    name,
    "sum_estimates",
    total.to_double(),
    estimated.to_double(),
    100.0 * (estimated - total).to_double() / total.to_double(),
    counts.length() * 8,
    cms.memory_bytes(),
    cms.to_bytes(),
  )
}

///|
fn latency() -> Unit raise {
  let values = []
  let n = 100000
  let shards = []
  for _ in 0..<4 {
    shards.push(@tdigest.TDigest::new())
  }
  for i in 0..<n {
    let u = ((i * 7919 % n).to_double() + 0.5) / n.to_double()
    let x = 10.0 / u.sqrt()
    values.push(x)
    shards[i % 4].add(x)
  }
  let digest = @tdigest.TDigest::new()
  for shard in shards {
    // Simulate transport between workers and the aggregator.
    digest.merge(@tdigest.TDigest::from_bytes(shard.to_bytes()))
  }
  values.sort()
  let raw = digest.to_bytes()
  for
    item in [
      ("P50", 0.5),
      ("P90", 0.9),
      ("P95", 0.95),
      ("P99", 0.99),
      ("P99.9", 0.999),
    ] {
    let (label, q) = item
    let rank = q * (n - 1).to_double()
    let i = rank.to_int()
    let exact = values[i] + (values[i + 1] - values[i]) * (rank - i.to_double())
    let est = digest.quantile(q)
    row(
      "TDigest",
      label,
      exact,
      est,
      100.0 * (est / exact - 1.0).abs(),
      values.length() * 8,
      digest.memory_bytes(),
      raw,
    )
  }
}

///|
fn main {
  println(
    "sketch,metric,exact,estimate,error_pct,exact_bytes,sketch_bytes,snapshot_bytes",
  )
  try {
    membership()
    frequencies(1024)
    frequencies(4096)
    latency()
  } catch {
    e => abort(e.to_string())
  }
}
