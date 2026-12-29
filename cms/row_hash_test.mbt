///|
test "increasing depth eliminates persistent power-of-two double hash collisions" {
  let shallow = @cms.CountMinSketch::new(64, 1)
  let deep = @cms.CountMinSketch::with_error_bounds(0.0425, 0.000001)
  assert_eq(deep.width(), 64)
  assert_eq(deep.depth(), 14)
  for s in [shallow, deep] {
    s.add_string("seen", count=100UL)
  }
  let mut collisions = 0
  let mut persistent = 0
  for i in 0..<100000 {
    let key = "unseen:" + i.to_string()
    if shallow.estimate_string(key) > 0UL {
      collisions += 1
    }
    if deep.estimate_string(key) > 4UL {
      persistent += 1
    }
  }
  assert_true(collisions > 1000)
  assert_eq(persistent, 0)
}

///|
test "v1 keeps its columns for reads, updates and merges but rejects mixed versions" {
  let raw = Bytes::from_array([
    77, 67, 77, 83, 1, 4, 0, 0, 0, 2, 0, 0, 0, 7, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 7, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    7, 0, 0, 0, 0, 0, 0, 0,
  ])
  let packed = @cms.CountMinSketch::from_bytes(raw, compact=true)
  assert_eq(packed.to_bytes(), raw)
  assert_eq(packed.estimate_string("legacy"), 7UL)
  packed.add_conservative_string("legacy", count=70000UL)
  assert_eq(
    @cms.CountMinSketch::from_bytes(packed.to_bytes()).estimate_string("legacy"),
    70007UL,
  )
  let old = @cms.CountMinSketch::from_bytes(raw)
  assert_eq(old.to_bytes(), raw)
  assert_eq(old.estimate_string("legacy"), 7UL)
  old.add_string("legacy")
  old.merge(@cms.CountMinSketch::from_json(old.to_json()))
  assert_eq(old.estimate_string("legacy"), 16UL)
  let fresh = @cms.CountMinSketch::new(4, 2)
  let before = fresh.to_bytes()
  assert_true(
    try {
      fresh.merge(old)
      false
    } catch {
      _ => true
    },
  )
  assert_eq(fresh.to_bytes(), before)
  assert_eq(before[4], b'\x02')
}

///|
test "string and byte columns match across mask and modulo paths" {
  for width in [1, 31, 32, 2048] {
    let a = @cms.CountMinSketch::new(width, 10, compact=true)
    let b = @cms.CountMinSketch::new(width, 10)
    for i in 0..<500 {
      let key = (if i % 7 == 0 { "月" } else { "id:" }) + i.to_string()
      a.add_string(key)
      b.add_bytes(@hash.encode_string(key))
    }
    assert_eq(a.to_bytes(), b.to_bytes())
  }
}
