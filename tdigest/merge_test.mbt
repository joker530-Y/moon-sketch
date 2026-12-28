///|
test "merge preserves source, weights, extrema and supports self merge" {
  let a = @tdigest.TDigest::new()
  let b = @tdigest.TDigest::new(compression=50.0)
  a.merge(b)
  b.add(-4.0, weight=2.5)
  b.add(8.0)
  a.merge(b)
  a.merge(a)
  assert_eq(a.total_weight(), 7.0)
  assert_eq(a.min(), -4.0)
  assert_eq(a.max(), 8.0)
  assert_eq(b.total_weight(), 3.5)
}

// Deterministic permutation of Pareto(alpha=2) latency samples.
// Compare against a sorted type-7 quantile, not the theoretical distribution.

///|
test "Pareto tail accuracy for one stream and four compacted shards" {
  let single = @tdigest.TDigest::new()
  let merged = @tdigest.TDigest::new()
  let shards = []
  for _ in 0..<4 {
    shards.push(@tdigest.TDigest::new())
  }
  let values = []
  let n = 100000
  for i in 0..<n {
    let u = ((i * 7919 % n).to_double() + 0.5) / n.to_double()
    let x = 10.0 / u.sqrt()
    values.push(x)
    single.add(x)
    shards[i % 4].add(x)
  }
  values.sort()
  for shard in shards {
    shard.compress()
    merged.merge(shard)
  }
  assert_eq(merged.total_weight(), n.to_double())
  assert_eq(merged.min(), values[0])
  assert_eq(merged.max(), values[n - 1])
  single.compress()
  println(
    "single bytes=\{single.memory_bytes()} merged bytes=\{merged.memory_bytes()}",
  )
  for q in [0.5, 0.9, 0.95, 0.99, 0.999] {
    let idx = q * (n - 1).to_double()
    let i = idx.to_int()
    let exact = values[i] + (idx - i.to_double()) * (values[i + 1] - values[i])
    let a = single.quantile(q)
    let b = merged.quantile(q)
    println("q=\{q} exact=\{exact} single=\{a} merged=\{b}")
    // Empirical regression threshold for this fixture only.
    let tolerance = 0.02
    assert_true((a / exact - 1.0).abs() < tolerance)
    assert_true((b / exact - 1.0).abs() < tolerance)
  }
}
