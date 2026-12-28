///|
test "merge is commutative and associative across overlapping streams" {
  let a = @bloom.BloomFilter::new(1000, 0.01)
  let b = @bloom.BloomFilter::new(1000, 0.01)
  let c = @bloom.BloomFilter::new(1000, 0.01)
  for i in 0..<400 {
    a.add_string(i.to_string())
    b.add_string((i + 200).to_string())
    c.add_string((i + 400).to_string())
  }
  let ab = @bloom.BloomFilter::from_bytes(a.to_bytes())
  ab.merge(b)
  let ba = @bloom.BloomFilter::from_bytes(b.to_bytes())
  ba.merge(a)
  assert_eq(ab.to_bytes(), ba.to_bytes())
  ab.merge(c)
  b.merge(c)
  a.merge(b)
  assert_eq(ab.to_bytes(), a.to_bytes())
}

///|
test "self merge is idempotent" {
  let a = @bloom.BloomFilter::new(1000, 0.01)
  a.add_string("first")
  a.add_string("first")
  let before = a.to_bytes()
  a.merge(a)
  assert_eq(a.to_bytes(), before)
}

///|
test "lower target rates trade storage for fewer false positives" {
  let mut last = 0
  let mut prev = 20001
  for p in [0.1, 0.01, 0.001] {
    let b = @bloom.BloomFilter::new(5000, p)
    for i in 0..<5000 {
      b.add_string(i.to_string())
    }
    let mut fp = 0
    for i in 5000..<25000 {
      if b.contains_string(i.to_string()) {
        fp += 1
      }
    }
    assert_true(b.memory_bytes() > last && fp < prev)
    assert_true(fp.to_double() < 40000.0 * p)
    last = b.memory_bytes()
    prev = fp
  }
}

///|
test "word boundaries preserve membership and logical size" {
  for m in [1, 63, 64, 65, 127, 128, 129] {
    let b = @bloom.BloomFilter::with_params(m, 3)
    for i in 0..<200 {
      b.add_string(i.to_string())
    }
    let restored = @bloom.BloomFilter::from_bytes(b.to_bytes())
    assert_true(restored.set_bits() <= m)
    assert_eq(restored.memory_bytes(), (m + 63) / 64 * 8)
    for i in 0..<200 {
      assert_true(restored.contains_string(i.to_string()))
    }
  }
}

///|
test "MBFM v1 little-endian word boundaries survive a string update" {
  let raw = Bytes::from_array([
    77, 66, 70, 77, 1, 65, 0, 0, 0, 1, 0, 0, 0, 2, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0,
    128, 1, 0, 0, 0, 0, 0, 0, 0,
  ])
  let b = @bloom.BloomFilter::from_bytes(raw)
  assert_eq(b.set_bits(), 3)
  assert_eq(b.to_bytes(), raw)
  let a = @bloom.BloomFilter::from_bytes(raw)
  b.add_string("abc")
  a.add_bytes(b"abc")
  assert_eq(b.to_bytes(), a.to_bytes())
}
