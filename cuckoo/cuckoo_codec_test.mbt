///|
test "delete removes existing entries without breaking neighbors" {
  let cf = @cuckoo.CuckooFilter::new(256)
  for i = 0; i < 120; i = i + 1 {
    assert_true(cf.insert_string("tok:" + i.to_string()))
  }
  assert_true(!cf.delete_string("tok:nonexistent"))
  for i = 0; i < 60; i = i + 1 {
    assert_true(cf.delete_string("tok:" + i.to_string()))
  }
  assert_eq(cf.len(), 60)
  for i = 60; i < 120; i = i + 1 {
    assert_true(cf.contains_string("tok:" + i.to_string()))
  }
  // Re-insert deleted keys
  for i = 0; i < 60; i = i + 1 {
    assert_true(cf.insert_string("tok:" + i.to_string()))
  }
  assert_eq(cf.len(), 120)
}

///|
test "capacity stress, high load factor, FPR, and graceful full-table failure" {
  let cf = @cuckoo.CuckooFilter::new(256)
  let mut inserted = 0
  let mut failed = false
  for i = 0; i < 400; i = i + 1 {
    if cf.insert_string("k:" + i.to_string()) {
      inserted += 1
    } else {
      failed = true
      break
    }
  }
  assert_true(failed)
  assert_true(cf.load_factor() > 0.75)
  assert_eq(cf.len(), inserted)
  // Rollback guarantees every accepted key is still present.
  for i = 0; i < inserted; i = i + 1 {
    assert_true(cf.contains_string("k:" + i.to_string()))
  }
  // Empirical FPR with 16-bit fingerprints should be well below 1%.
  let mut fps = 0
  let probes = 2000
  for i = 0; i < probes; i = i + 1 {
    if cf.contains_string("unseen:" + i.to_string()) {
      fps += 1
    }
  }
  assert_true(fps.to_double() / probes.to_double() < 0.01)
}

///|
test "binary serialization round-trip and validation" {
  let cf = @cuckoo.CuckooFilter::new(512)
  for i = 0; i < 200; i = i + 1 {
    assert_true(cf.insert_string("u:" + i.to_string()))
  }
  let raw = cf.to_bytes()
  let restored = @cuckoo.CuckooFilter::from_bytes(raw)
  assert_eq(restored.len(), cf.len())
  assert_eq(restored.capacity(), cf.capacity())
  for i = 0; i < 200; i = i + 1 {
    assert_true(restored.contains_string("u:" + i.to_string()))
  }
  let bad = try {
    ignore(@cuckoo.CuckooFilter::from_bytes(b"BAD!\x01"))
    false
  } catch {
    @cuckoo.SerializationError(_) => true
    _ => false
  }
  assert_true(bad)
}
