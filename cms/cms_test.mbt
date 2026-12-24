///|
test "parameter validation and error-bound sizing" {
  let s = @cms.CountMinSketch::with_error_bounds(0.01, 0.01)
  // w = ceil(e / 0.01) = 272, d = ceil(ln(100)) = 5
  assert_eq(s.width(), 272)
  assert_eq(s.depth(), 5)
  assert_eq(s.memory_bytes(), 272 * 5 * 8)
  let bad_dim = try {
    ignore(@cms.CountMinSketch::new(0, 4))
    false
  } catch {
    @cms.InvalidParameter(_) => true
    _ => false
  }
  assert_true(bad_dim)
  let bad_eps = try {
    ignore(@cms.CountMinSketch::with_error_bounds(0.0, 0.01))
    false
  } catch {
    @cms.InvalidParameter(_) => true
    _ => false
  }
  assert_true(bad_eps)
}

///|
test "exact counts on small stream and clear" {
  let s = @cms.CountMinSketch::new(256, 4)
  s.add_string("alpha", count=3UL)
  s.add_string("beta", count=7UL)
  s.add_bytes(b"gamma", count=2UL)
  assert_eq(s.estimate_string("alpha"), 3UL)
  assert_eq(s.estimate_string("beta"), 7UL)
  assert_eq(s.estimate_bytes(b"gamma"), 2UL)
  assert_eq(s.estimate_string("missing"), 0UL)
  assert_eq(s.total_count(), 12UL)
  s.clear()
  assert_eq(s.total_count(), 0UL)
  assert_eq(s.estimate_string("beta"), 0UL)
}

///|
test "non-underestimation invariant and conservative update tightness" {
  let std = @cms.CountMinSketch::new(64, 4)
  let cu = @cms.CountMinSketch::new(64, 4)
  let n_keys = 300
  let truth : Array[UInt64] = []
  for i = 0; i < n_keys; i = i + 1 {
    let freq = if i < 5 { (50 - i * 8).to_uint64() } else { 1UL }
    truth.push(freq)
    let k = "ep:/v1/" + i.to_string()
    std.add_string(k, count=freq)
    cu.add_conservative_string(k, count=freq)
  }
  let mut std_err_sum = 0UL
  let mut cu_err_sum = 0UL
  for i = 0; i < n_keys; i = i + 1 {
    let k = "ep:/v1/" + i.to_string()
    let es = std.estimate_string(k)
    let ec = cu.estimate_string(k)
    let t = truth[i]
    // Strict non-underestimation invariant for both variants
    assert_true(es >= t)
    assert_true(ec >= t)
    // Conservative update never overestimates more than standard update
    assert_true(ec <= es)
    std_err_sum += es - t
    cu_err_sum += ec - t
  }
  assert_true(cu_err_sum <= std_err_sum)
}
