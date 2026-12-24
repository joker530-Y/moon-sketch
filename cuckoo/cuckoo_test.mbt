///|
test "new validates capacity and rounds buckets to power of two" {
  let cf = @cuckoo.CuckooFilter::new(100)
  assert_eq(cf.len(), 0)
  assert_eq(cf.capacity(), 128)
  assert_eq(cf.load_factor(), 0.0)
  let bad = try {
    ignore(@cuckoo.CuckooFilter::new(0))
    false
  } catch {
    @cuckoo.InvalidParameter(_) => true
    _ => false
  }
  assert_true(bad)
}

///|
test "basic insert, duplicate handling, and lookup" {
  let cf = @cuckoo.CuckooFilter::new(64)
  assert_true(cf.insert_string("session:1"))
  assert_true(cf.insert_string("session:2"))
  assert_true(cf.insert_bytes(b"session:3"))
  assert_true(cf.insert_string("session:1"))
  assert_eq(cf.len(), 4)
  assert_true(cf.contains_string("session:1"))
  assert_true(cf.contains_string("session:2"))
  assert_true(cf.contains_bytes(b"session:3"))
  assert_true(!cf.contains_string("session:missing"))
  assert_true(cf.load_factor() > 0.0)
}

///|
test "zero false negatives across kick-out relocations" {
  let cf = @cuckoo.CuckooFilter::new(1024)
  let n = 800
  for i = 0; i < n; i = i + 1 {
    assert_true(cf.insert_string("item:" + i.to_string()))
  }
  assert_eq(cf.len(), n)
  for i = 0; i < n; i = i + 1 {
    assert_true(cf.contains_string("item:" + i.to_string()))
  }
}
