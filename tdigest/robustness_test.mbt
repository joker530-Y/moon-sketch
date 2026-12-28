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
