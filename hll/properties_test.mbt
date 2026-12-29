///|
test "merge is commutative and associative across overlapping streams" {
  let a = @hll.HyperLogLog::new(10)
  let b = @hll.HyperLogLog::new(10)
  let c = @hll.HyperLogLog::new(10)
  for i in 0..<400 {
    a.add_string(i.to_string())
    b.add_string((i + 200).to_string())
    c.add_string((i + 400).to_string())
  }
  let ab = @hll.HyperLogLog::from_bytes(a.to_bytes())
  ab.merge(b)
  let ba = @hll.HyperLogLog::from_bytes(b.to_bytes())
  ba.merge(a)
  assert_eq(ab.to_bytes(), ba.to_bytes())
  ab.merge(c)
  b.merge(c)
  a.merge(b)
  assert_eq(ab.to_bytes(), a.to_bytes())
}

///|
test "self merge is idempotent" {
  let a = @hll.HyperLogLog::new(10)
  a.add_string("first")
  a.add_string("first")
  let before = a.to_bytes()
  a.merge(a)
  assert_eq(a.to_bytes(), before)
}

///|
test "precision sweep with repeated integer keys" {
  for p in [8, 10, 12, 14] {
    let h = @hll.HyperLogLog::new(p)
    for i in 0..<100000 {
      h.add_u64((i % 25000).to_uint64())
    }
    assert_eq(h.memory_bytes(), 1 << p)
    assert_true((h.count() / 25000.0 - 1.0).abs() < 4.0 * h.relative_error())
  }
}

///|
test "restored registers can continue ingesting" {
  let h = @hll.HyperLogLog::new(8)
  for i in 0..<500 {
    h.add_u64(i.to_uint64())
  }
  let copy = @hll.HyperLogLog::from_bytes(h.to_bytes())
  for i in 500..<2000 {
    h.add_u64(i.to_uint64())
    copy.add_u64(i.to_uint64())
  }
  assert_eq(copy.to_bytes(), h.to_bytes())
}

///|
test "string registers equal byte registers at every precision" {
  for p in 4..<=16 {
    let a = @hll.HyperLogLog::new(p)
    let b = @hll.HyperLogLog::new(p)
    for i in 0..<4096 {
      let key = (if i % 5 == 0 { "🌙" } else { "id:" }) + i.to_string()
      a.add_string(key)
      b.add_bytes(@hash.encode_string(key))
    }
    assert_eq(a.to_bytes(), b.to_bytes())
  }
}
