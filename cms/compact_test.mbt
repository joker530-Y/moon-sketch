///|
test "compact counters retain UInt64 precision and identical MCMS bytes" {
  let full = @cms.CountMinSketch::new(16, 4)
  let compact = @cms.CountMinSketch::new(16, 4, compact=true)
  assert_eq(compact.memory_bytes(), 128)
  for k in ["a", "é🌍", "42"] {
    for w in [65534UL, 1UL, 1UL, 9007199254740993UL] {
      for s in [full, compact] {
        s.add_conservative_string(k, count=w)
      }
      assert_eq(full.to_bytes(), compact.to_bytes())
    }
  }
  assert_true(compact.memory_bytes() > 128)
  assert_eq(
    @cms.CountMinSketch::from_json(compact.to_json(), compact=true).to_bytes(),
    full.to_bytes(),
  )
  let d = @cms.CountMinSketch::from_bytes(compact.to_bytes(), compact=true)
  d.merge(full)
  full.merge(compact)
  assert_eq(d.to_bytes(), full.to_bytes())
  compact.clear()
  assert_eq(compact.memory_bytes(), 128)
  assert_eq(compact.estimate_string("a"), 0UL)
}

///|
test "compact heavy hitter copies overflow counters independently" {
  let h = @cms.HeavyHitter::new(2, 64, 4, compact=true)
  h.observe("a", count=99999UL)
  let copy = h.sketch()
  h.clear()
  assert_eq(copy.estimate_string("a"), 99999UL)
  copy.add_string("a", count=0xffffffffffffffffUL)
  assert_eq(copy.estimate_string("a"), 0xffffffffffffffffUL)
}

///|
test "same counter budget reduces collisions on a dense stream" {
  let a = @cms.CountMinSketch::new(256, 4)
  let b = @cms.CountMinSketch::new(1024, 4, compact=true)
  for i in 0..<2000 {
    for s in [a, b] {
      s.add_conservative_string(i.to_string(), count=3UL)
    }
  }
  assert_eq(a.memory_bytes(), b.memory_bytes())
  let mut x = 0UL
  let mut y = 0UL
  for i in 0..<2000 {
    x += a.estimate_string(i.to_string()) - 3UL
    y += b.estimate_string(i.to_string()) - 3UL
  }
  assert_true(y * 2UL < x)
}

///|
test "packed sizing preserves dimensions and checked failures do not mutate overflow" {
  let a = @cms.CountMinSketch::with_error_bounds(0.01, 0.01)
  let b = @cms.CountMinSketch::with_error_bounds(0.01, 0.01, compact=true)
  assert_eq(a.width(), b.width())
  assert_eq(a.depth(), b.depth())
  assert_eq(a.memory_bytes(), b.memory_bytes() * 4)
  b.add_checked_string("hot", count=0xffffffffffffffffUL)
  let raw = b.to_bytes()
  assert_true(
    try {
      b.add_checked_bytes(b"hot")
      false
    } catch {
      _ => true
    },
  )
  assert_eq(b.to_bytes(), raw)
}
