///|
test "merge is commutative and associative across overlapping streams" {
  let a = @cms.CountMinSketch::new(64, 4)
  let b = @cms.CountMinSketch::new(64, 4)
  let c = @cms.CountMinSketch::new(64, 4)
  for i in 0..<400 {
    a.add_string(i.to_string())
    b.add_string((i + 200).to_string())
    c.add_string((i + 400).to_string())
  }
  let ab = @cms.CountMinSketch::from_bytes(a.to_bytes())
  ab.merge(b)
  let ba = @cms.CountMinSketch::from_bytes(b.to_bytes())
  ba.merge(a)
  assert_eq(ab.to_bytes(), ba.to_bytes())
  ab.merge(c)
  b.merge(c)
  a.merge(b)
  assert_eq(ab.to_bytes(), a.to_bytes())
}

///|
test "self merge doubles frequencies" {
  let a = @cms.CountMinSketch::new(64, 4)
  a.add_string("first")
  a.add_string("first")

  a.merge(a)
  assert_eq(a.estimate_string("first"), 4UL)
  assert_eq(a.total_count(), 4UL)
}

///|
test "tighter error bounds cost space and reduce aggregate overcount" {
  let mut last = 0
  let mut prev = 10000000UL
  for bounds in [(0.1, 0.1), (0.02, 0.01), (0.005, 0.001)] {
    let (eps, delta) = bounds
    let s = @cms.CountMinSketch::with_error_bounds(eps, delta)
    for i in 0..<1000 {
      s.add_string(i.to_string(), count=10UL)
    }
    let mut over = 0UL
    for i in 0..<1000 {
      let n = s.estimate_string(i.to_string())
      assert_true(n >= 10UL)
      over += n - 10UL
    }
    assert_true(s.memory_bytes() > last && over < prev)
    last = s.memory_bytes()
    prev = over
  }
}

///|
test "zero weight leaves both update modes unchanged" {
  let s = @cms.CountMinSketch::new(4, 2)
  s.add_bytes(b"key", count=42UL)
  let before = s.to_bytes()
  s.add_bytes(b"key", count=0UL)
  s.add_conservative_bytes(b"other", count=0UL)
  assert_eq(s.to_bytes(), before)
}
