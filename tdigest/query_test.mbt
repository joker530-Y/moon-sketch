///|
test "query indexes are lazy, independent of snapshots and reset on every mutation" {
  let d = @tdigest.TDigest::new()
  for i in 0..<4000 {
    d.add(i.to_double())
  }
  let raw = d.to_bytes()
  let size = d.memory_bytes()
  let bytes = (d.centroid_count() + 1) * 8
  ignore(d.quantile(0.5))
  assert_eq(d.query_index_bytes(), 0)
  for _ in 0..<8 {
    ignore(d.quantile(0.5))
  }
  assert_eq(d.query_index_bytes(), bytes)
  for _ in 0..<8 {
    ignore(d.cdf(1520.5))
  }
  assert_eq(d.query_index_bytes(), 2 * bytes)
  assert_eq(d.memory_bytes(), size)
  assert_eq(d.to_bytes(), raw)
  let other = @tdigest.TDigest::from_json(d.to_json())
  assert_eq(other.query_index_bytes(), 0)
  d.add(8888.0)
  d.compress()
  assert_eq(d.query_index_bytes(), 0)
  for _ in 0..<8 {
    ignore(d.quantile(0.5))
  }
  d.merge(other)
  assert_eq(d.query_index_bytes(), 0)
  for _ in 0..<8 {
    ignore(d.cdf(200.0))
  }
  d.clear()
  assert_eq(d.query_index_bytes(), 0)
  d.add(7.0)
  assert_eq(d.quantile(0.5), 7.0)
}

///|
test "indexed weighted quantiles and CDF agree exactly with a fresh scan" {
  for fractional in [false, true] {
    let d = @tdigest.TDigest::new()
    for i in 0..<3000 {
      let x = if i % 7 == 0 {
        42.0
      } else if i % 11 == 0 {
        100000.0
      } else {
        (i * 7919 % 3000).to_double()
      }
      let w = if fractional {
        (i % 9 + 1).to_double() / 13.0
      } else {
        (i % 3 + 1).to_double()
      }
      d.add(x, weight=w)
    }
    let raw = d.to_bytes()
    for i in 0..<=512 {
      let cold = @tdigest.TDigest::from_bytes(raw)
      let q = (i * 157 % 513).to_double() / 512.0
      let x = if i % 3 == 0 { 42.0 } else { q * 4000.0 }
      assert_eq(d.quantile(q), cold.quantile(q))
      assert_eq(d.cdf(x), @tdigest.TDigest::from_bytes(raw).cdf(x))
    }
    assert_eq(d.to_bytes(), raw)
  }
}

///|
test "indexed legacy CDF preserves original summation, gap policy and bytes" {
  let d = @tdigest.TDigest::new()
  for i in 0..<40 {
    d.add((if i < 20 { 0.0 } else { 1000.0 }) + i.to_double(), weight=0.3)
  }
  let v2 = d.to_bytes().to_array()
  v2[4] = 2
  let v1 = Bytes::from_array(v2)[:41 + 16 * 40].to_owned().to_array()
  v1[4] = 1
  for bytes in [Bytes::from_array(v1), Bytes::from_array(v2)] {
    for policy in [true, false] {
      let warm = @tdigest.TDigest::from_bytes(bytes, p221_gaps=policy)
      for i in 0..<80 {
        let x = if i % 2 == 0 { 21.0 } else { i.to_double() / 2.0 }
        let cold = @tdigest.TDigest::from_bytes(bytes, p221_gaps=policy)
        assert_eq(warm.cdf(x), cold.cdf(x))
        assert_eq(warm.quantile(0.49), cold.quantile(0.49))
      }
      assert_true(warm.query_index_bytes() > 0)
      assert_eq(warm.to_bytes(), bytes)
    }
  }
}
