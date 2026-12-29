///|
test "subnormal weights retain finite scale-independent ranks after restore" {
  let d = @tdigest.TDigest::new()
  let tiny = 1UL.reinterpret_as_double()
  d.add(1.0, weight=tiny)
  d.add(2.0, weight=tiny)
  let raw = d.to_bytes()
  for
    sample in [
      d,
      @tdigest.TDigest::from_bytes(raw),
      @tdigest.TDigest::from_json(d.to_json()),
    ] {
    for q in [0.01, 0.1, 0.5, 0.9] {
      assert_eq(
        sample.quantile(q),
        if q < 0.5 {
          1.0
        } else if q == 0.5 {
          1.5
        } else {
          2.0
        },
      )
    }
    assert_eq(sample.cdf(1.0), 0.25)
    assert_eq(sample.to_bytes(), raw)
  }
}

///|
test "remote clusters cannot hide the gap around p90" {
  for k in [5, 10, 20, 100] {
    let d = @tdigest.TDigest::new()
    for i in 0..<10000 {
      let j = i * 7919 % 10000
      let x = j.to_double()
      d.add(
        if j >= 10000 - k {
          1.0e6 + x
        } else {
          (if j < 9010 { 10.0 } else { 1000.0 }) + x / 10000.0
        },
      )
    }
    let raw = d.to_bytes()
    for
      s in [
        d,
        @tdigest.TDigest::from_bytes(raw),
        @tdigest.TDigest::from_json(d.to_json()),
      ] {
      for _ in 0..<3 {
        assert_true((s.quantile(0.9) - 10.89991).abs() < 0.002)
        assert_true((s.cdf(500.0) - 0.901).abs() < 1.0e-8)
      }
      assert_eq(s.to_bytes(), raw)
    }
  }
}

///|
test "dominant point survives long tails, order changes and shard restores" {
  for order in [0, 1, 2] {
    for count in [1, 4] {
      let parts = Array::makei(count, _ => @tdigest.TDigest::new())
      for i in 0..<10000 {
        let j = if order == 0 {
          i
        } else if order == 1 {
          9999 - i
        } else {
          i * 7919 % 10000
        }
        parts[i % count].add(
          if j < 9000 {
            0.0
          } else {
            (j - 8999).to_double()
          },
        )
      }
      let merged = @tdigest.TDigest::new()
      for part in parts {
        merged.merge(@tdigest.TDigest::from_bytes(part.to_bytes()))
      }
      for d in [merged, @tdigest.TDigest::from_json(merged.to_json())] {
        for _ in 0..<3 {
          assert_eq(d.quantile(0.899), 0.0)
          assert_true((d.cdf(0.0) - 0.45).abs() < 1.0e-12)
          assert_true(d.quantile(0.901) > 0.0)
        }
      }
    }
  }
}

///|
test "descending remote cluster is a large fraction of the early stream" {
  for n in [10000, 1000000] {
    let d = @tdigest.TDigest::new()
    for i in 0..<n {
      let j = n - 1 - i
      let x = j.to_double() / n.to_double()
      d.add(
        if j >= n - n / 100 {
          1.0e6 + j.to_double()
        } else if x < 0.901 {
          10.0 + x
        } else {
          1000.0 + x
        },
      )
    }
    assert_true((d.quantile(0.9) - 10.9).abs() < 0.002)
    assert_true((d.cdf(500.0) - 0.901).abs() < 1.0e-8)
  }
}

///|
test "incremental compression preserves P3.2 weighted ties and restores" {
  let d = @tdigest.TDigest::new()
  for i in 1..<=192 {
    d.add(
      if i % 5 == 0 {
        0.0
      } else {
        (i * 7919 % 997).to_double()
      },
      weight=[0.25, 1.0, 2.0, 1.5][i % 4],
    )
    if i % 64 == 0 {
      d.compress()
    }
  }
  // Captured with the full sort at 6365336. A different ordering of
  // equal means can change the following centroid boundaries.
  let raw = d.to_bytes()
  assert_eq(raw.length(), 1215)
  for s in [d, @tdigest.TDigest::from_bytes(raw)] {
    assert_true((s.cdf(50.0) - 0.24023383871665904).abs() < 1.0e-12)
    assert_eq(s.to_bytes(), raw)
  }
}
