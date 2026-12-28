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

///|
test "unrepresentable increments fail before changing a digest or its wire format" {
  let d = @tdigest.TDigest::new()
  d.add(2.0, weight=1.7976931348623157e308)
  let before = d.to_bytes()
  let tiny = @tdigest.TDigest::new()
  tiny.add(0.0, weight=6.0e291)
  for i in [1, 0] {
    assert_true(
      try {
        d.add(i.to_double(), weight=6.0e291)
        false
      } catch {
        @tdigest.InvalidParameter(_) => true
        _ => false
      },
    )
  }
  for pair in [(d, tiny), (tiny, d)] {
    let (a, b) = pair
    let snapshot = a.to_bytes()
    assert_true(
      try {
        a.merge(b)
        false
      } catch {
        @tdigest.InvalidParameter(_) => true
        _ => false
      },
    )
    assert_eq(a.to_bytes(), snapshot)
  }
  assert_eq(@tdigest.TDigest::from_bytes(d.to_bytes()).to_bytes(), before)
}
