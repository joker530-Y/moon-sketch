///|
fn relative_err(est : Double, actual : Int32) -> Double {
  let a = actual.to_double()
  let diff = est - a
  (if diff < 0.0 { -diff } else { diff }) / a
}

///|
test "cardinality accuracy across 100, 1000, 10000, and 50000 unique items" {
  let h = @hll.HyperLogLog::new(12)
  let mut inserted = 0
  let checkpoints = [100, 1000, 10000, 50000]
  for i = 0; i < checkpoints.length(); i = i + 1 {
    let target = checkpoints[i]
    while inserted < target {
      h.add_string("user:" + inserted.to_string())
      inserted += 1
    }
    let err = relative_err(h.count(), target)
    // p=12 has standard error ~1.625%; 5% is >3x sigma.
    assert_true(err < 0.05)
  }
}

///|
test "2-shard and 4-shard distributed merge equals single-instance ingestion" {
  let single = @hll.HyperLogLog::new(12)
  let s0 = @hll.HyperLogLog::new(12)
  let s1 = @hll.HyperLogLog::new(12)
  let q0 = @hll.HyperLogLog::new(12)
  let q1 = @hll.HyperLogLog::new(12)
  let q2 = @hll.HyperLogLog::new(12)
  let q3 = @hll.HyperLogLog::new(12)
  for i = 0; i < 4000; i = i + 1 {
    let v = i.to_uint64()
    single.add_u64(v)
    if i % 2 == 0 {
      s0.add_u64(v)
    } else {
      s1.add_u64(v)
    }
    match i % 4 {
      0 => q0.add_u64(v)
      1 => q1.add_u64(v)
      2 => q2.add_u64(v)
      _ => q3.add_u64(v)
    }
  }
  s0.merge(s1)
  assert_eq(s0.to_bytes(), single.to_bytes())
  q0.merge(q1)
  q0.merge(q2)
  q0.merge(q3)
  assert_eq(q0.to_bytes(), single.to_bytes())
}

///|
test "merge rejects mismatched precision" {
  let a = @hll.HyperLogLog::new(10)
  let b = @hll.HyperLogLog::new(12)
  let rejected = try {
    a.merge(b)
    false
  } catch {
    @hll.PrecisionMismatch(..) => true
    _ => false
  }
  assert_true(rejected)
}

///|
test "binary serialization round-trip and corrupt header rejection" {
  let h = @hll.HyperLogLog::new(10)
  for i = 0; i < 2000; i = i + 1 {
    h.add_string("evt:" + i.to_string())
  }
  let raw = h.to_bytes()
  assert_eq(raw.length(), 6 + 1024)
  let restored = @hll.HyperLogLog::from_bytes(raw)
  assert_eq(restored.precision(), 10)
  assert_eq(restored.count(), h.count())
  let bad = try {
    ignore(@hll.HyperLogLog::from_bytes(b"NOPE\x01\x0a"))
    false
  } catch {
    @hll.SerializationError(_) => true
    _ => false
  }
  assert_true(bad)
}
