///|
test "discrete tails preserve type 7 quantiles and rank across input orders and shard counts" {
  for cutoff in [99000, 99900] {
    let q = cutoff.to_double() / 100000.0
    for shards in [1, 4, 8] {
      let parts = []
      for _ in 0..<shards {
        parts.push(@tdigest.TDigest::new())
      }
      for i in 0..<100000 {
        let j = match shards {
          1 => i
          4 => 99999 - i
          _ => i * 7919 % 100000
        }
        parts[i % shards].add(if j < cutoff { 10.0 } else { 1000.0 })
      }
      let d = @tdigest.TDigest::new()
      for part in parts {
        d.merge(@tdigest.TDigest::from_bytes(part.to_bytes()))
      }
      let exact = 10.0 + 990.0 * (1.0 - q)
      assert_true((d.quantile(q) - exact).abs() < 1.0e-7)
      assert_true((d.cdf(500.0) - q).abs() < 1.0e-12)
      assert_eq(d.centroid_count(), 2)
    }
  }
}

///|
test "continuous Pareto rank error stays bounded after sorted and reverse ingestion" {
  for reverse in [true, false] {
    let d = @tdigest.TDigest::new()
    for i in 0..<50000 {
      let j = if reverse { 49999 - i } else { i }
      d.add(10.0 / ((j.to_double() + 0.5) / 50000.0).sqrt())
    }
    for q in [0.5, 0.9, 0.99, 0.999] {
      let x = d.quantile(q)
      let rank = 1.0 - 100.0 / (x * x)
      assert_true((rank - q).abs() < 0.002)
    }
  }
}
