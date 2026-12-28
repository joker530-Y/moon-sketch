///|
test "separated continuous modes preserve the rank boundary after merging and restore" {
  for cut in [8990, 9010] {
    let a = @tdigest.TDigest::new()
    let b = @tdigest.TDigest::new()
    for i in 0..<10000 {
      let j = i * 7919 % 10000
      let x = (if j < cut { -500.0 } else { 80.0 }) + j.to_double() / 10000.0
      (if i % 2 == 0 { a } else { b }).add(x)
    }
    a.compress()
    b.compress()
    a.merge(b)
    for d in [a, @tdigest.TDigest::from_bytes(a.to_bytes())] {
      assert_true((d.cdf(0.0) - cut.to_double() / 10000.0).abs() < 1.0e-9)
      assert_true(
        (d.quantile(0.9) - (if cut > 9000 { -499.1 } else { 80.9 })).abs() <
        0.05,
      )
      assert_true(d.quantile(0.898) <= d.quantile(0.902))
    }
  }
}

///|
test "rank immediately inside a mode uses its edge, not the last merged centroid" {
  let d = @tdigest.TDigest::new()
  for i in 0..<100000 {
    let j = i * 7919 % 100000
    let x = j.to_double() / 100000.0
    d.add(if j < 90010 { 10.0 + x } else { 1000.0 + x })
  }
  assert_true((d.quantile(0.9) - 10.9).abs() < 0.001)
  assert_true((d.cdf(10.9) - 0.9).abs() < 0.001)
}

///|
test "one remote outlier cannot hide a continuous gap" {
  for n in [10000, 1000000] {
    let d = @tdigest.TDigest::new()
    for i in 0..<n {
      let j = (i.to_int64() * 7919L % n.to_int64()).to_int()
      let x = j.to_double() / n.to_double()
      d.add(
        if j == n - 1 {
          1.0e6
        } else if x < 0.901 {
          10.0 + x
        } else {
          1000.0 + x
        },
      )
    }
    assert_true((d.quantile(0.9) - 10.9).abs() < 0.002)
    assert_true((d.cdf(500.0) - 0.901).abs() < 1.0e-8)
  }
}

///|
test "integer mass across a gap matches repeated type 7 samples in either order" {
  for stride in [1, 3, 7919, 9999] {
    let weighted = @tdigest.TDigest::new()
    let repeated = @tdigest.TDigest::new()
    for i in 0..<10000 {
      let j = i * stride % 10000
      let x = (if j < 9000 { 10.0 } else { 1000.0 }) + j.to_double() / 10000.0
      weighted.add(x, weight=2.0)
      repeated.add(x)
      repeated.add(x)
    }
    for
      d in [
        weighted,
        repeated,
        @tdigest.TDigest::from_bytes(weighted.to_bytes()),
      ] {
      for t in [0.0, 0.1, 0.5, 0.9, 1.0] {
        let q = (17999.0 + t) / 19999.0
        assert_true((d.quantile(q) - (10.8999 + 990.0001 * t)).abs() < 1.0e-7)
      }
    }
  }
}
