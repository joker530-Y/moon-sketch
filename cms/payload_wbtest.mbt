///|
test "packed payload arithmetic exceeds 2 GiB without allocating the table" {
  assert_eq(packed_payload(536870906, 268435453), 3758096342L)
  assert_eq(payload_int32(3758096342L), 2147483647)
  let s = CountMinSketch::new(2, 1, compact=true)
  s.add_string("hot", count=65535UL)
  assert_eq(s.memory_bytes64(), 16L)
  assert_eq(s.memory_bytes(), 16)
}
