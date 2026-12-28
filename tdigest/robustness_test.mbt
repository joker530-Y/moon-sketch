///|
test "subnormal weights retain finite scale-independent ranks after restore" {
  let d = @tdigest.TDigest::new()
  let tiny = 1UL.reinterpret_as_double()
  d.add(1.0, weight=tiny)
  d.add(2.0, weight=tiny)
  let raw = d.to_bytes()
  for
    sample in [
      d,
      @tdigest.TDigest::from_bytes(raw),
      @tdigest.TDigest::from_json(d.to_json()),
    ] {
    for q in [0.01, 0.1, 0.5, 0.9] {
      assert_eq(
        sample.quantile(q),
        if q < 0.5 {
          1.0
        } else if q == 0.5 {
          1.5
        } else {
          2.0
        },
      )
    }
    assert_eq(sample.cdf(1.0), 0.25)
    assert_eq(sample.to_bytes(), raw)
  }
}

///|
test "remote clusters cannot hide the gap around p90" {
  for k in [5, 10, 20, 100] {
    let d = @tdigest.TDigest::new()
    for i in 0..<10000 {
      let j = i * 7919 % 10000
      let x = j.to_double()
      d.add(
        if j >= 10000 - k {
          1.0e6 + x
        } else {
          (if j < 9010 { 10.0 } else { 1000.0 }) + x / 10000.0
        },
      )
    }
    let raw = d.to_bytes()
    for
      s in [
        d,
        @tdigest.TDigest::from_bytes(raw),
        @tdigest.TDigest::from_json(d.to_json()),
      ] {
      for _ in 0..<3 {
        assert_true((s.quantile(0.9) - 10.89991).abs() < 0.002)
        assert_true((s.cdf(500.0) - 0.901).abs() < 1.0e-8)
      }
      assert_eq(s.to_bytes(), raw)
    }
  }
}
