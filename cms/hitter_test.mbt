///|
test "zero weight must not create a candidate" {
  let h = @cms.HeavyHitter::new(2, 32, 2)
  h.observe("ghost", count=0UL)
  assert_eq(h.top_k().length(), 0)
}

///|
test "mutating an exported sketch cannot invalidate candidates" {
  let h = @cms.HeavyHitter::new(1, 32, 2)
  h.observe("x", count=9UL)
  h.sketch().clear()
  assert_eq(h.sketch().total_count(), 9UL)
  let (key, count) = h.top_k()[0]
  assert_eq(key, "x")
  assert_eq(count, 9UL)
}

///|
test "colliding estimates are refreshed before replacement and ties retain incumbents" {
  let h = @cms.HeavyHitter::new(1, 1, 2)
  h.observe("a", count=10UL)
  h.observe("b")
  let (key, count) = h.top_k()[0]
  assert_eq(key, "a")
  assert_eq(count, 11UL)
}

///|
test "clear restores empty tracker and fresh stream agrees with exact top three" {
  let h = @cms.HeavyHitter::new(3, 1024, 4)
  h.observe("old", count=9999UL)
  h.clear()
  assert_eq(h.top_k().length(), 0)
  assert_eq(h.sketch().total_count(), 0UL)
  for i in 0..<50 {
    h.observe(i.to_string(), count=(i + 1).to_uint64())
  }
  let result = h.top_k()
  assert_eq(result.length(), 3)
  for i in 0..<3 {
    let (key, count) = result[i]
    assert_eq(key, (49 - i).to_string())
    assert_eq(count, (50 - i).to_uint64())
  }
}
