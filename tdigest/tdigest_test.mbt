///|
test "weighted singleton and reuse" {
  let d = @tdigest.TDigest::new()
  d.add(7.0, weight=0.25)
  assert_eq(d.total_weight(), 0.25)
  assert_eq(d.quantile(0.5), 7.0)
  assert_eq(d.cdf(7.0), 0.5)
  d.clear()
  assert_eq(d.total_weight(), 0.0)
  d.add(-1.0)
  assert_eq(d.min(), -1.0)
  assert_eq(d.max(), -1.0)
}

///|
test "uniform stream compresses and preserves monotone quantiles and ranks" {
  let d = @tdigest.TDigest::new()
  for i in 0..<20000 {
    d.add((19999 - i).to_double())
  }
  assert_true(d.memory_bytes() < 16000)
  d.compress()
  assert_true(d.centroid_count() < 150)
  assert_eq(d.quantile(0.0), 0.0)
  assert_eq(d.quantile(1.0), 19999.0)
  let mut prev = -1.0
  for i in 0..<=1000 {
    let q = i.to_double() / 1000.0
    let x = d.quantile(q)
    assert_true(x >= prev && (x - 19999.0 * q).abs() < 20.0)
    assert_true((d.cdf(q * 19999.0) - q).abs() < 0.001)
    prev = x
  }
}

///|
test "constant stream assigns exact midrank" {
  let d = @tdigest.TDigest::new()
  for _ in 0..<10000 {
    d.add(42.0)
  }
  assert_eq(d.quantile(0.01), 42.0)
  assert_eq(d.cdf(42.0), 0.5)
  assert_eq(d.cdf(41.0), 0.0)
  assert_eq(d.cdf(43.0), 1.0)
}

///|
test "invalid input leaves state unchanged" {
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  for a in [nan, inf, -inf, 9.99] {
    assert_true(
      try {
        ignore(@tdigest.TDigest::new(compression=a))
        false
      } catch {
        @tdigest.InvalidParameter(_) => true
        _ => false
      },
    )
  }
  let d = @tdigest.TDigest::new(compression=10.0)
  for a in [nan, inf, -inf] {
    assert_true(
      try {
        d.add(a)
        false
      } catch {
        @tdigest.InvalidParameter(_) => true
        _ => false
      },
    )
  }
  for w in [nan, inf, -inf, 0.0, -1.0] {
    assert_true(
      try {
        d.add(1.0, weight=w)
        false
      } catch {
        @tdigest.InvalidParameter(_) => true
        _ => false
      },
    )
  }
  assert_eq(d.total_weight(), 0.0)
  d.add(0.0, weight=1.0e308)
  assert_true(
    try {
      d.add(2.0, weight=1.0e308)
      false
    } catch {
      @tdigest.InvalidParameter(_) => true
      _ => false
    },
  )
  assert_eq(d.max(), 0.0)
}

///|
test "empty and invalid queries raise" {
  let d = @tdigest.TDigest::new()
  assert_true(
    try {
      ignore(d.quantile(0.5))
      false
    } catch {
      @tdigest.EmptyDigest => true
      _ => false
    },
  )
  assert_true(
    try {
      ignore(d.cdf(1.0))
      false
    } catch {
      @tdigest.EmptyDigest => true
      _ => false
    },
  )
  d.add(1.0)
  for q in [-0.1, 1.1, 0.0 / 0.0] {
    assert_true(
      try {
        ignore(d.quantile(q))
        false
      } catch {
        @tdigest.InvalidParameter(_) => true
        _ => false
      },
    )
  }
}

///|
test "weighted ranks and interpolation across extreme values" {
  let d = @tdigest.TDigest::new()
  d.add(-1.0e308, weight=1.5)
  d.add(1.0e308, weight=0.5)
  assert_eq(d.cdf(-1.0e308), 0.375)
  assert_eq(d.cdf(0.0), 0.625)
  assert_eq(d.quantile(0.625), 0.0)
}
