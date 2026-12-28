///|
test "BloomFilter JSON preserves binary snapshot through text transport" {
  let d = @bloom.BloomFilter::new(100, 0.01)
  d.add_string("月亮")
  let text = d.to_json().stringify()
  let copy = @bloom.BloomFilter::from_json(@json.parse(text))
  assert_eq(copy.to_bytes(), d.to_bytes())
}

///|
test "CountMinSketch JSON preserves binary snapshot through text transport" {
  let d = @cms.CountMinSketch::new(16, 2)
  d.add_string("large", count=9007199254740993UL)
  let text = d.to_json().stringify()
  let copy = @cms.CountMinSketch::from_json(@json.parse(text))
  assert_eq(copy.to_bytes(), d.to_bytes())
}

///|
test "HyperLogLog JSON preserves binary snapshot through text transport" {
  let d = @hll.HyperLogLog::new(8)
  d.add_u64(123UL)
  let text = d.to_json().stringify()
  let copy = @hll.HyperLogLog::from_json(@json.parse(text))
  assert_eq(copy.to_bytes(), d.to_bytes())
}

///|
test "CuckooFilter JSON preserves binary snapshot through text transport" {
  let d = @cuckoo.CuckooFilter::new(16)
  assert_true(d.insert_string("item"))
  let text = d.to_json().stringify()
  let copy = @cuckoo.CuckooFilter::from_json(@json.parse(text))
  assert_eq(copy.to_bytes(), d.to_bytes())
}

///|
test "TDigest JSON preserves binary snapshot through text transport" {
  let d = @tdigest.TDigest::new()
  d.add(-3.125, weight=0.125)
  d.add(11.0)
  let text = d.to_json().stringify()
  let copy = @tdigest.TDigest::from_json(@json.parse(text))
  assert_eq(copy.to_bytes(), d.to_bytes())
}

///|
test "JSON rejects missing data, wrong value type, malformed base64, truncated and foreign snapshots" {
  let foreign = @hll.HyperLogLog::new(4).to_json()
  let cases : Array[Json] = [
    Json::null(),
    {},
    { "base64": 42 },
    { "base64": "#!" },
    { "base64": "AQ==" },
    foreign,
  ]
  for value in cases {
    assert_true(
      try {
        ignore(@cms.CountMinSketch::from_json(value))
        false
      } catch {
        @cms.SerializationError(_) => true
        _ => false
      },
    )
  }
}
