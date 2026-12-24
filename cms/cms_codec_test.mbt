///|
test "2-shard merge equals single-instance sketch" {
  let a = @cms.CountMinSketch::new(128, 4)
  let b = @cms.CountMinSketch::new(128, 4)
  let single = @cms.CountMinSketch::new(128, 4)
  for i = 0; i < 400; i = i + 1 {
    let k = "route:" + (i % 50).to_string()
    single.add_string(k)
    if i % 2 == 0 {
      a.add_string(k)
    } else {
      b.add_string(k)
    }
  }
  a.merge(b)
  assert_eq(a.to_bytes(), single.to_bytes())
  assert_eq(a.total_count(), 400UL)
}

///|
test "merge rejects mismatched dimensions" {
  let a = @cms.CountMinSketch::new(64, 4)
  let b = @cms.CountMinSketch::new(128, 4)
  let rejected = try {
    a.merge(b)
    false
  } catch {
    @cms.DimensionMismatch(..) => true
    _ => false
  }
  assert_true(rejected)
}

///|
test "binary serialization round-trip and corrupt header rejection" {
  let s = @cms.CountMinSketch::new(64, 3)
  s.add_string("/api/chat", count=42UL)
  s.add_string("/api/search", count=17UL)
  let raw = s.to_bytes()
  assert_eq(raw.length(), 21 + 64 * 3 * 8)
  let restored = @cms.CountMinSketch::from_bytes(raw)
  assert_eq(restored.width(), 64)
  assert_eq(restored.depth(), 3)
  assert_eq(restored.total_count(), 59UL)
  assert_eq(restored.estimate_string("/api/chat"), 42UL)
  assert_eq(restored.estimate_string("/api/search"), 17UL)
  let bad = try {
    ignore(@cms.CountMinSketch::from_bytes(b"NOPE\x01"))
    false
  } catch {
    @cms.SerializationError(_) => true
    _ => false
  }
  assert_true(bad)
}

///|
test "HeavyHitter recovers top-5 hot keys on skewed 10000-event stream" {
  let hh = @cms.HeavyHitter::new(5, 256, 4)
  // Skewed Zipf-like workload: 5 hot endpoints receive bulk of 10,000 events.
  let hot_keys = [
    "/api/chat", "/api/completions", "/api/embeddings", "/api/models", "/api/health",
  ]
  let hot_weights = [2800, 1800, 1200, 900, 600]
  for i = 0; i < hot_keys.length(); i = i + 1 {
    for _j = 0; _j < hot_weights[i]; _j = _j + 1 {
      hh.observe(hot_keys[i])
    }
  }
  // Remaining 2,700 events spread over 270 cold endpoints (10 hits each).
  for i = 0; i < 2700; i = i + 1 {
    hh.observe("/cold/" + (i % 270).to_string())
  }
  assert_eq(hh.sketch().total_count(), 10000UL)
  let top = hh.top_k()
  assert_eq(top.length(), 5)
  for i = 0; i < 5; i = i + 1 {
    let (k, est) = top[i]
    assert_eq(k, hot_keys[i])
    assert_true(est >= hot_weights[i].to_uint64())
  }
}
