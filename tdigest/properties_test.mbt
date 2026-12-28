///|
test "compression sweep measures tail rank error and centroid payload" {
  let mut last = 0
  for compression in [50.0, 100.0, 200.0] {
    let d = @tdigest.TDigest::new(compression~)
    for i in 0..<30000 {
      d.add((i * 7919 % 30000).to_double())
    }
    d.compress()
    assert_true(d.memory_bytes() > last && d.memory_bytes() < 16000)
    last = d.memory_bytes()
    for q in [0.01, 0.5, 0.95, 0.99, 0.999] {
      assert_true((d.quantile(q) / 29999.0 - q).abs() < 0.002)
    }
  }
}

///|
test "merge overflow preserves both snapshots" {
  let a = @tdigest.TDigest::new()
  let b = @tdigest.TDigest::new()
  a.add(1.0, weight=1.0e308)
  b.add(2.0, weight=1.0e308)
  let left = a.to_bytes()
  let right = b.to_bytes()
  assert_true(
    try {
      a.merge(b)
      false
    } catch {
      @tdigest.InvalidParameter(_) => true
      _ => false
    },
  )
  assert_eq(a.to_bytes(), left)
  assert_eq(b.to_bytes(), right)
}
