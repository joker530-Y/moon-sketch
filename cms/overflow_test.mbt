///|
test "ordinary and conservative counters saturate instead of wrapping" {
  let limit = 0xffffffffffffffffUL
  for conservative in [true, false] {
    let s = @cms.CountMinSketch::new(32, 3)
    s.add_string("x", count=limit - 1UL)
    if conservative {
      s.add_conservative_string("x", count=2UL)
    } else {
      s.add_string("x", count=2UL)
    }
    assert_eq(s.total_count(), limit)
    assert_eq(s.estimate_string("x"), limit)
    assert_eq(
      @cms.CountMinSketch::from_bytes(s.to_bytes()).total_count(),
      limit,
    )
  }
}

///|
test "overflowing merge is rejected before any write" {
  let a = @cms.CountMinSketch::new(32, 3)
  let b = @cms.CountMinSketch::new(32, 3)
  a.add_string("x", count=0xffffffffffffffffUL)
  b.add_string("y")
  let before = a.to_bytes()
  assert_true(
    try {
      a.merge(b)
      false
    } catch {
      _ => true
    },
  )
  assert_eq(a.to_bytes(), before)
}

///|
test "checked updates fail atomically even when only the total would overflow" {
  let d = @cms.CountMinSketch::new(128, 4)
  d.add_checked_string("x", count=0xffffffffffffffffUL)
  let raw = d.to_bytes()
  assert_true(
    try {
      d.add_checked_bytes(b"y", conservative=true)
      false
    } catch {
      @cms.InvalidParameter(_) => true
      _ => false
    },
  )
  assert_eq(d.to_bytes(), raw)
  d.add_checked_string("x", count=0UL)
  assert_eq(d.to_bytes(), raw)
}
