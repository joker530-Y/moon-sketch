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
