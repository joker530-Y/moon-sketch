///|
test "optimal sizing matches Bloom filter theory" {
  // n = 10_000, p = 0.01 => m ≈ 95_851 bits, k = 7
  let m = @bloom.optimal_bit_count(10000, 0.01)
  let k = @bloom.optimal_hash_count(m, 10000)
  assert_true(m >= 95800 && m <= 95900)
  assert_eq(k, 7)
}

///|
test "new rejects invalid parameters" {
  let bad_n = try {
    ignore(@bloom.BloomFilter::new(0, 0.01))
    false
  } catch {
    @bloom.InvalidParameter(_) => true
    _ => false
  }
  assert_true(bad_n)
  let bad_p = try {
    ignore(@bloom.BloomFilter::new(100, 1.0))
    false
  } catch {
    @bloom.InvalidParameter(_) => true
    _ => false
  }
  assert_true(bad_p)
}

///|
test "basic insert, query, and clear" {
  let bf = @bloom.BloomFilter::new(100, 0.01)
  assert_eq(bf.set_bits(), 0)
  assert_eq(bf.estimated_count(), 0.0)
  assert_true(!bf.contains_string("alpha"))
  bf.add_string("alpha")
  bf.add_string("beta")
  bf.add_bytes(b"gamma")
  assert_true(bf.contains_string("alpha"))
  assert_true(bf.contains_string("beta"))
  assert_true(bf.contains_bytes(b"gamma"))
  assert_true(!bf.contains_string("delta"))
  assert_true(bf.set_bits() > 0)
  assert_true(bf.estimated_count() > 1.5 && bf.estimated_count() < 5.0)
  bf.clear()
  assert_eq(bf.set_bits(), 0)
  assert_true(!bf.contains_string("alpha"))
}
