///|
test "zero false negatives and empirical FPR bound over 5000 keys" {
  let n = 5000
  let bf = @bloom.BloomFilter::new(n, 0.01)
  for i = 0; i < n; i = i + 1 {
    bf.add_string("member:" + i.to_string())
  }
  // Zero false negatives invariant
  for i = 0; i < n; i = i + 1 {
    assert_true(bf.contains_string("member:" + i.to_string()))
  }
  // Empirical FPR over 5000 unseen keys (target 1%, bound < 2.5%)
  let mut false_positives = 0
  for i = 0; i < n; i = i + 1 {
    if bf.contains_string("probe:" + i.to_string()) {
      false_positives += 1
    }
  }
  let fpr = false_positives.to_double() / n.to_double()
  assert_true(fpr < 0.025)
  let est = bf.estimated_count()
  assert_true(est > 4500.0 && est < 5500.0)
}

///|
test "distributed merge equals single-instance insertion" {
  let a = @bloom.BloomFilter::with_params(4096, 5)
  let b = @bloom.BloomFilter::with_params(4096, 5)
  let combined = @bloom.BloomFilter::with_params(4096, 5)
  for i = 0; i < 200; i = i + 1 {
    let k = "key-" + i.to_string()
    combined.add_string(k)
    if i % 2 == 0 {
      a.add_string(k)
    } else {
      b.add_string(k)
    }
  }
  a.merge(b)
  assert_eq(a.to_bytes(), combined.to_bytes())
}

///|
test "merge rejects mismatched dimensions" {
  let a = @bloom.BloomFilter::with_params(1024, 4)
  let b = @bloom.BloomFilter::with_params(2048, 4)
  let rejected = try {
    a.merge(b)
    false
  } catch {
    @bloom.DimensionMismatch(..) => true
    _ => false
  }
  assert_true(rejected)
}

///|
test "binary serialization round-trip and corrupt header rejection" {
  let bf = @bloom.BloomFilter::new(1000, 0.01)
  for i = 0; i < 300; i = i + 1 {
    bf.add_string("doc:" + i.to_string())
  }
  let raw = bf.to_bytes()
  let restored = @bloom.BloomFilter::from_bytes(raw)
  assert_eq(restored.bit_count(), bf.bit_count())
  assert_eq(restored.hash_count(), bf.hash_count())
  assert_eq(restored.set_bits(), bf.set_bits())
  for i = 0; i < 300; i = i + 1 {
    assert_true(restored.contains_string("doc:" + i.to_string()))
  }
  let bad = try {
    ignore(@bloom.BloomFilter::from_bytes(b"NOPE\x01"))
    false
  } catch {
    @bloom.SerializationError(_) => true
    _ => false
  }
  assert_true(bad)
}
