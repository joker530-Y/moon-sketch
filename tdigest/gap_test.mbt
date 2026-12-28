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
