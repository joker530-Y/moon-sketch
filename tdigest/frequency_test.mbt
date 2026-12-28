///|
test "frequency weights match expanded samples including the gap between atoms" {
  let a = @tdigest.TDigest::new()
  let b = @tdigest.TDigest::new()
  a.add(0.0, weight=99.0)
  for _ in 0..<99 {
    b.add(0.0)
  }
  a.add(100.0)
  b.add(100.0)
  for d in [a, b, @tdigest.TDigest::from_bytes(a.to_bytes())] {
    assert_eq(d.quantile(0.95), 0.0)
    assert_true((d.quantile(0.99) - 1.0).abs() < 1.0e-9)
    assert_eq(d.cdf(1.0), 0.99)
    assert_eq(d.cdf(0.0), 0.495)
  }
}

///|
test "three point distribution preserves an interior atom" {
  let d = @tdigest.TDigest::new()
  d.add(-1.0)
  d.add(7.0, weight=998.0)
  d.add(10.0)
  assert_eq(d.quantile(0.1), 7.0)
  assert_eq(d.quantile(0.99), 7.0)
  assert_eq(d.cdf(9.0), 0.999)
}

///|
test "legacy v1 centroids keep their interpolation and bytes" {
  let raw = Bytes::from_array([
    77, 84, 68, 71, 1, 0, 0, 0, 0, 0, 0, 89, 64, 0, 0, 0, 0, 0, 0, 89, 64, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 89, 64, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 192, 88, 64, 0, 0, 0, 0, 0, 0, 89, 64, 0, 0, 0, 0, 0, 0, 240,
    63,
  ])
  let d = @tdigest.TDigest::from_bytes(raw)
  assert_eq(d.to_bytes(), raw)
  assert_true((d.quantile(0.95) - 91.0).abs() < 1.0e-9)
}

///|
test "a dominant point keeps its rank interval beyond the histogram limit" {
  let d = @tdigest.TDigest::new()
  for i in 0..<200 {
    d.add(i.to_double())
  }
  d.add(1000.0, weight=10000.0)
  for i in 0..<200 {
    d.add(2000.0 + i.to_double())
  }
  for s in [d, @tdigest.TDigest::from_bytes(d.to_bytes())] {
    assert_eq(s.quantile(0.1), 1000.0)
    assert_eq(s.quantile(0.95), 1000.0)
    assert_true((s.cdf(500.0) - 200.0 / 10400.0).abs() < 0.001)
  }
}
