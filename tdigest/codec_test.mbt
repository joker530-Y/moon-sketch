///|
test "empty and weighted snapshot round trip" {
  let d = @tdigest.TDigest::new(compression=75.0)
  assert_eq(@tdigest.TDigest::from_bytes(d.to_bytes()).total_weight(), 0.0)
  for i in 0..<5000 {
    d.add(i.to_double(), weight=0.25)
  }
  let raw = d.to_bytes()
  let restored = @tdigest.TDigest::from_bytes(raw)
  assert_eq(restored.to_bytes(), raw)
  assert_eq(restored.total_weight(), 1250.0)
  for q in [0.0, 0.5, 0.99, 1.0] {
    assert_eq(restored.quantile(q), d.quantile(q))
  }
  restored.add(9999.0)
  assert_eq(restored.max(), 9999.0)
}

///|
fn rejected(data : Bytes) -> Bool {
  try {
    ignore(@tdigest.TDigest::from_bytes(data))
    false
  } catch {
    @tdigest.SerializationError(_) => true
    _ => false
  }
}

///|
test "reject corrupt magic, version, count, truncation and trailing data" {
  let d = @tdigest.TDigest::new()
  d.add(1.0)
  let raw = d.to_bytes()
  for i in 0..<raw.length() {
    assert_true(rejected(raw[:i].to_owned()))
  }
  for i in [0, 4, 37, 40] {
    let bytes = raw.to_array()
    bytes[i] = 0xff
    assert_true(rejected(Bytes::from_array(bytes)))
  }
  assert_true(rejected(raw + b"x"))
}

///|
test "reject invalid weights, nonfinite fields, unsorted means and inconsistent totals" {
  let d = @tdigest.TDigest::new()
  d.add(0.0)
  d.add(1.0)
  d.add(2.0)
  let raw = d.to_bytes()
  for off in [5, 13, 21, 29, 41, 49] {
    let bytes = raw.to_array()
    bytes[off + 6] = 0xff
    bytes[off + 7] = 0x7f
    assert_true(rejected(Bytes::from_array(bytes)))
  }
  for off in [49, 73] {
    let bytes = raw.to_array()
    for i in 0..<8 {
      bytes[off + i] = 0
    }
    assert_true(rejected(Bytes::from_array(bytes)))
  }
  let bytes = raw.to_array()
  bytes[13 + 7] = 0x41
  assert_true(rejected(Bytes::from_array(bytes)))
}

///|
test "invalid v2 histogram and point flags fail closed" {
  let d = @tdigest.TDigest::new()
  d.add(5.0, weight=2.0)
  let raw = d.to_bytes()
  assert_eq(raw[4], b'\x02')
  for i in [raw.length() - 2, raw.length() - 1] {
    let bytes = raw.to_array()
    bytes[i] = 2
    assert_true(rejected(Bytes::from_array(bytes)))
  }
  let bad = raw.to_array()
  bad[bad.length() - 1] = 0
  assert_true(rejected(Bytes::from_array(bad)))
}

///|
test "frozen MTDG v1 and v2 preserve mid-ranks across large gaps" {
  let v1 = Bytes::from_array([
    77, 84, 68, 71, 1, 0, 0, 0, 0, 0, 0, 89, 64, 0, 0, 0, 0, 0, 0, 0, 64, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 64, 89, 64, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 224, 63, 0, 0, 0, 0, 0, 0, 240, 63, 0, 0, 0, 0, 0, 0, 224,
    63, 0, 0, 0, 0, 0, 0, 89, 64, 0, 0, 0, 0, 0, 0, 224, 63, 0, 0, 0, 0, 0, 64, 89,
    64, 0, 0, 0, 0, 0, 0, 224, 63,
  ])
  let v2 = v1.to_array()
  v2[4] = 2
  for _ in 0..<5 {
    v2.push(0)
  }
  for raw in [v1, Bytes::from_array(v2)] {
    let d = @tdigest.TDigest::from_bytes(raw)
    let prior = @tdigest.TDigest::from_json(d.to_json(), p221_gaps=true)
    assert_eq(prior.quantile(0.45), 1.0)
    assert_eq(prior.cdf(10.0), 0.5)
    assert_eq(prior.to_bytes(), raw)
    prior.add(102.0, weight=0.5)
    let upgraded = prior.to_bytes()
    assert_eq(upgraded[4], b'\x04')
    let restored = @tdigest.TDigest::from_bytes(upgraded)
    assert_eq(restored.quantile(0.45), prior.quantile(0.45))
    assert_eq(restored.to_bytes(), upgraded)
    let bad = upgraded.to_array()
    bad[41 + 16 * 5] = 1
    assert_true(rejected(Bytes::from_array(bad)))
    for s in [d, @tdigest.TDigest::from_json(d.to_json())] {
      assert_true((s.quantile(0.45) - 30.7).abs() < 1.0e-10)
      assert_true((s.cdf(10.0) - 0.3977272727272727).abs() < 1.0e-10)
      assert_eq(s.to_bytes(), raw)
    }
  }
}

///|
test "published 0.1.0 v3 preserves outlier interpolation until mutation" {
  // Captured from the published JS Release writer with weights
  // 800.5, 100.5, 50.5, 43.5, then five unit observations.
  let json : Json = {
    "base64": "TVRERwMAAAAAAABZQAAAAAAAQI9AAAAAAAAAJEAAAAAAiIQuQQkAAAAAAAAAAAAkQAAAAAAABIlAAAAAAAAAJkAAAAAAACBZQAAAAAAAQI9AAAAAAABASUAAAAAAAEiPQAAAAAAAwEVAAAAAAICELkEAAAAAAADwPwAAAACChC5BAAAAAAAA8D8AAAAAhIQuQQAAAAAAAPA/AAAAAIaELkEAAAAAAADwPwAAAACIhC5BAAAAAAAA8D8AAAAAAAAAAAAA",
  }
  let original = @tdigest.TDigest::from_json(json)
  let raw = original.to_bytes()
  assert_eq(raw[4], b'\x03')
  for d in [original, @tdigest.TDigest::from_bytes(raw)] {
    d.merge(@tdigest.TDigest::new())
    assert_true((d.quantile(0.9) - 656.1423841059602).abs() < 1.0e-10)
    assert_true((d.cdf(500.0) - 0.8880801314459049).abs() < 1.0e-12)
    assert_eq(d.to_bytes(), raw)
    assert_eq(d.to_json(), json)
    d.add(10.0)
    let upgraded = d.to_bytes()
    assert_eq(upgraded[4], b'\x04')
    assert_true(d.quantile(0.9) < 12.0)
    assert_eq(
      @tdigest.TDigest::from_bytes(upgraded).quantile(0.9),
      d.quantile(0.9),
    )
  }
}
