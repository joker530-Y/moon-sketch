///|
test "duplicate deletion removes exactly one occurrence" {
  let c = @cuckoo.CuckooFilter::new(8)
  for _ in 0..<3 {
    assert_true(c.insert_bytes(b""))
  }
  for i in 0..<3 {
    assert_true(c.contains_bytes(b""))
    assert_true(c.delete_bytes(b""))
    assert_eq(c.len(), 2 - i)
  }
  assert_false(c.delete_bytes(b""))
}

///|
test "failed placement restores the exact bucket layout" {
  let c = @cuckoo.CuckooFilter::new(16)
  for i in 0..<=16 {
    let before = c.to_bytes()
    if !c.insert_string(i.to_string()) {
      assert_eq(c.to_bytes(), before)
      return
    }
  }
  fail("inserted beyond physical capacity")
}

///|
test "repeated fill and drain cycles free all slots" {
  let c = @cuckoo.CuckooFilter::new(512)
  for round in 0..<20 {
    for i in 0..<320 {
      assert_true(c.insert_string((round * 320 + i).to_string()))
    }
    for i in 0..<320 {
      assert_true(c.delete_string((round * 320 + i).to_string()))
    }
    assert_eq(c.len(), 0)
  }
}
