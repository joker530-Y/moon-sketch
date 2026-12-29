///|
test "sorted weights near max Double round trip after add and merge" {
  let weights = [
    3.595386269724631e306, 8.988465674311579e306, 1.6718546154219537e308,
  ]
  for
    order in [[3, 2, 1], [3, 1, 2], [2, 3, 1], [1, 3, 2], [1, 2, 3], [2, 1, 3]] {
    for merge in [false, true] {
      let d = @tdigest.TDigest::new()
      for i, x in order {
        if merge {
          let part = @tdigest.TDigest::new()
          part.add(x.to_double(), weight=weights[i])
          d.merge(part)
        } else {
          d.add(x.to_double(), weight=weights[i])
        }
      }
      let raw = d.to_bytes()
      assert_eq(raw[4], b'\x02')
      for
        restored in [
          @tdigest.TDigest::from_bytes(raw),
          @tdigest.TDigest::from_json(d.to_json()),
        ] {
        assert_eq(restored.to_bytes(), raw)
        assert_eq(restored.total_weight(), d.total_weight())
        assert_eq(restored.quantile(0.5), order[2].to_double())
      }
      // A second huge bin must not be accepted by an overflow fallback.
      let bad = raw.to_array()
      for j in 0..<8 {
        bad[49 + j] = raw[13 + j]
        bad[65 + j] = raw[13 + j]
      }
      assert_true(rejected(Bytes::from_array(bad)))
    }
  }
}
