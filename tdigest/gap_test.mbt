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
