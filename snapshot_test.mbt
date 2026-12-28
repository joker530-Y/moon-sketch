///|
fn changed(raw : Bytes, offset : Int32, value : Byte) -> Bytes {
  let bytes = raw.to_array()
  bytes[offset] = value
  Bytes::from_array(bytes)
}

///|
fn bloom_rejects(raw : Bytes) -> Bool {
  try {
    ignore(@bloom.BloomFilter::from_bytes(raw))
    false
  } catch {
    @bloom.SerializationError(_) => true
    _ => false
  }
}

///|
test "bloom rejects all truncated prefixes and trailing bytes" {
  let raw = @bloom.BloomFilter::with_params(65, 3).to_bytes()
  for i in 0..<raw.length() {
    assert_true(bloom_rejects(raw[:i].to_owned()))
  }
  assert_true(bloom_rejects(raw + b"x"))
}

///|
test "bloom rejects unsupported version and invalid dimensions" {
  let raw = @bloom.BloomFilter::with_params(65, 3).to_bytes()
  assert_true(bloom_rejects(changed(raw, 4, 2)))
  for offset in [5, 9, 13] {
    assert_true(bloom_rejects(changed(raw, offset, 0)))
  }
}

///|
fn cms_rejects(raw : Bytes) -> Bool {
  try {
    ignore(@cms.CountMinSketch::from_bytes(raw))
    false
  } catch {
    @cms.SerializationError(_) => true
    _ => false
  }
}

///|
test "cms rejects all truncated prefixes and trailing bytes" {
  let raw = @cms.CountMinSketch::new(7, 2).to_bytes()
  for i in 0..<raw.length() {
    assert_true(cms_rejects(raw[:i].to_owned()))
  }
  assert_true(cms_rejects(raw + b"x"))
}

///|
test "cms rejects unsupported version and invalid dimensions" {
  let raw = @cms.CountMinSketch::new(7, 2).to_bytes()
  assert_true(cms_rejects(changed(raw, 4, 3)))
  for offset in [5, 9] {
    assert_true(cms_rejects(changed(raw, offset, 0)))
  }
}

///|
fn hll_rejects(raw : Bytes) -> Bool {
  try {
    ignore(@hll.HyperLogLog::from_bytes(raw))
    false
  } catch {
    @hll.SerializationError(_) => true
    _ => false
  }
}

///|
test "hll rejects all truncated prefixes and trailing bytes" {
  let raw = @hll.HyperLogLog::new(4).to_bytes()
  for i in 0..<raw.length() {
    assert_true(hll_rejects(raw[:i].to_owned()))
  }
  assert_true(hll_rejects(raw + b"x"))
}

///|
test "hll rejects unsupported version and invalid dimensions" {
  let raw = @hll.HyperLogLog::new(4).to_bytes()
  assert_true(hll_rejects(changed(raw, 4, 2)))
  for offset in [5] {
    assert_true(hll_rejects(changed(raw, offset, 0)))
  }
}

///|
fn cuckoo_rejects(raw : Bytes) -> Bool {
  try {
    ignore(@cuckoo.CuckooFilter::from_bytes(raw))
    false
  } catch {
    @cuckoo.SerializationError(_) => true
    _ => false
  }
}

///|
test "cuckoo rejects all truncated prefixes and trailing bytes" {
  let raw = @cuckoo.CuckooFilter::new(8).to_bytes()
  for i in 0..<raw.length() {
    assert_true(cuckoo_rejects(raw[:i].to_owned()))
  }
  assert_true(cuckoo_rejects(raw + b"x"))
}

///|
test "cuckoo rejects unsupported version and invalid dimensions" {
  let raw = @cuckoo.CuckooFilter::new(8).to_bytes()
  assert_true(cuckoo_rejects(changed(raw, 4, 2)))
  for offset in [5] {
    assert_true(cuckoo_rejects(changed(raw, offset, 0)))
  }
}

///|
test "HLL rejects ranks beyond the remaining hash bits" {
  let raw = @hll.HyperLogLog::new(4).to_bytes()
  assert_true(hll_rejects(changed(raw, 6, 62)))
}

///|
test "Bloom rejects set padding beyond bit count" {
  let raw = @bloom.BloomFilter::with_params(65, 3).to_bytes()
  assert_true(bloom_rejects(changed(raw, 25, 2)))
}

///|
test "Cuckoo rejects inconsistent occupied count" {
  let raw = @cuckoo.CuckooFilter::new(8).to_bytes()
  assert_true(cuckoo_rejects(changed(raw, 9, 1)))
}

///|
test "CMS rejects overflowing dimension product" {
  let raw = @cms.CountMinSketch::new(1, 1).to_bytes()
  let bytes = raw[:21].to_owned()
  // Both dimensions are 65536, with no counter payload.
  let wide = changed(changed(bytes, 5, 0), 7, 1)
  assert_true(cms_rejects(changed(changed(wide, 9, 0), 11, 1)))
}

///|
test "Cuckoo rejects dimensions that wrap slot count to zero" {
  let raw = @cuckoo.CuckooFilter::new(8).to_bytes()
  assert_true(
    cuckoo_rejects(changed(changed(raw[:13].to_owned(), 5, 0), 8, 64)),
  )
}

///|
test "CMS cannot restore counters exceeding total in either hash version" {
  let s = @cms.CountMinSketch::new(1, 1)
  s.add_string("x", count=10UL)
  let bad = changed(s.to_bytes(), 13, 0)
  for version in [1, 2] {
    assert_true(cms_rejects(changed(bad, 4, version.to_byte())))
  }
}
