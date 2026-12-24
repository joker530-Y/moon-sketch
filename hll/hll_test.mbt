///|
test "precision validation and empty estimate" {
  let h = @hll.HyperLogLog::new(12)
  assert_eq(h.precision(), 12)
  assert_eq(h.register_count(), 4096)
  assert_eq(h.memory_bytes(), 4096)
  assert_eq(h.count(), 0.0)
  assert_true(h.relative_error() > 0.015 && h.relative_error() < 0.018)
  let low = try {
    ignore(@hll.HyperLogLog::new(3))
    false
  } catch {
    @hll.InvalidPrecision(_) => true
    _ => false
  }
  assert_true(low)
  let high = try {
    ignore(@hll.HyperLogLog::new(17))
    false
  } catch {
    @hll.InvalidPrecision(_) => true
    _ => false
  }
  assert_true(high)
}

///|
test "small cardinality linear counting accuracy and duplicate invariance" {
  let h = @hll.HyperLogLog::new(12)
  for i = 0; i < 10; i = i + 1 {
    h.add_string("u:" + i.to_string())
  }
  let c10 = h.count()
  assert_true(c10 > 8.5 && c10 < 11.5)
  // Re-inserting duplicates must not change the estimate.
  for _r = 0; _r < 5; _r = _r + 1 {
    for i = 0; i < 10; i = i + 1 {
      h.add_string("u:" + i.to_string())
    }
  }
  assert_eq(h.count(), c10)
  for i = 10; i < 100; i = i + 1 {
    h.add_string("u:" + i.to_string())
  }
  let c100 = h.count()
  assert_true(c100 > 90.0 && c100 < 110.0)
  h.clear()
  assert_eq(h.count(), 0.0)
}
