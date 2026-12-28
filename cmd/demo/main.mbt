///|
fn round2(x : Double) -> Double {
  let scaled = (x * 100.0 + 0.5).to_int()
  scaled.to_double() / 100.0
}

///|
fn main {
  let total_events = 20000
  let hot_endpoints = [
    "/api/v1/chat", "/api/v1/completions", "/api/v1/embeddings", "/api/v1/models",
    "/api/v1/health",
  ]
  let hot_counts = [4600, 3200, 2100, 1500, 1100]
  // Exact ground truth for comparison
  let exact_users : @hashset.HashSet[String] = @hashset.HashSet([])
  // Sharded HLL estimators (p = 12, 4096 bytes each)
  let hll_a = @hll.HyperLogLog::new(12) catch { _ => abort("hll init failed") }
  let hll_b = @hll.HyperLogLog::new(12) catch { _ => abort("hll init failed") }
  // HeavyHitter backed by Count-Min Sketch (conservative update)
  let hh = @cms.HeavyHitter::new(5, 256, 4) catch {
    _ => abort("heavy hitter init failed")
  }
  // BloomFilter for seen-user membership check (5,000 items, 1% FPR)
  let bf = @bloom.BloomFilter::new(5000, 0.01) catch {
    _ => abort("bloom init failed")
  }
  // CuckooFilter for active session tracking with deletion support
  let cf = @cuckoo.CuckooFilter::new(2048) catch {
    _ => abort("cuckoo init failed")
  }
  let left = @tdigest.TDigest::new() catch { _ => abort("digest init failed") }
  let right = @tdigest.TDigest::new() catch { _ => abort("digest init failed") }
  let latencies = []
  let mut seq = 0
  fn observe(endpoint : String) -> Unit {
    let user = "user:" + (seq % 4500).to_string()
    exact_users.insert(user)
    // Deterministic Pareto latency in milliseconds for each request.
    let u = ((seq * 7919 % total_events).to_double() + 0.5) /
      total_events.to_double()
    let latency = 10.0 / u.sqrt()
    latencies.push(latency)
    let (users, digest) = if seq % 2 == 0 {
      (hll_a, left)
    } else {
      (hll_b, right)
    }
    users.add_string(user)
    digest.add(latency) catch {
      _ => abort("latency update failed")
    }
    bf.add_string(user)
    hh.observe(endpoint)
    seq += 1
  }
  for i, count in hot_counts {
    for _ in 0..<count {
      observe(hot_endpoints[i])
    }
  }
  let tail_events = total_events - seq
  for j in 0..<tail_events {
    observe("/api/v1/item/" + (j % 500).to_string())
  }
  left.merge(right) catch {
    _ => abort("digest merge failed")
  }
  latencies.sort()
  // Merge shard B into shard A
  hll_a.merge(hll_b) catch {
    _ => abort("hll merge failed")
  }
  let exact_uv = exact_users.length()
  let est_uv = hll_a.count()
  let diff = est_uv - exact_uv.to_double()
  let rel_err_pct = (if diff < 0.0 { -diff } else { diff }) /
    exact_uv.to_double() *
    100.0
  // BloomFilter empirical FPR over 5,000 unseen probes
  let probes = 5000
  let mut false_positives = 0
  for i = 0; i < probes; i = i + 1 {
    if bf.contains_string("guest:" + i.to_string()) {
      false_positives += 1
    }
  }
  let fpr_pct = false_positives.to_double() / probes.to_double() * 100.0
  // CuckooFilter active sessions & revocation demo
  for i = 0; i < 1000; i = i + 1 {
    ignore(cf.insert_string("sess:" + i.to_string()))
  }
  let before_revoke = cf.len()
  let mut revoked = 0
  for i = 0; i < 250; i = i + 1 {
    if cf.delete_string("sess:" + i.to_string()) {
      revoked += 1
    }
  }
  let after_revoke = cf.len()
  println("=== moon-sketch Streaming Analytics Demo ===")
  println("Events processed: " + seq.to_string() + " (2 shards)")
  println("")
  println("[1] HyperLogLog (p=12, 2-shard merge)")
  println("  Exact unique users : " + exact_uv.to_string())
  println("  HLL estimate       : " + round2(est_uv).to_string())
  println("  Relative error     : " + round2(rel_err_pct).to_string() + "%")
  println(
    "  Register memory    : " + hll_a.memory_bytes().to_string() + " bytes",
  )
  println("")
  println("[2] CountMinSketch + HeavyHitter (Top-5 endpoints, 256x4)")
  let top = hh.top_k()
  for i = 0; i < top.length(); i = i + 1 {
    let (k, est) = top[i]
    println(
      "  #" +
      (i + 1).to_string() +
      " " +
      k +
      " => exact=" +
      hot_counts[i].to_string() +
      ", est=" +
      est.to_string(),
    )
  }
  println(
    "  Table memory       : " +
    hh.sketch().memory_bytes().to_string() +
    " bytes",
  )
  println("")
  println("[3] BloomFilter (n=5000, target FPR=1.0%)")
  println("  False positives    : " + false_positives.to_string() + "/5000")
  println("  Empirical FPR      : " + round2(fpr_pct).to_string() + "%")
  println("  Bitset memory      : " + bf.memory_bytes().to_string() + " bytes")
  println("")
  println("[4] CuckooFilter (active sessions + revocation)")
  println(
    "  Before revoke      : " +
    before_revoke.to_string() +
    " (load=" +
    round2(cf.load_factor() * 100.0).to_string() +
    "% after revoke)",
  )
  println(
    "  Revoked            : " +
    revoked.to_string() +
    " -> remaining=" +
    after_revoke.to_string(),
  )
  println("  Bucket memory      : " + cf.memory_bytes().to_string() + " bytes")
  println("")
  println("[5] TDigest latency (ms, 2-shard merge)")
  for
    item in [
      ("P50", 0.5),
      ("P90", 0.9),
      ("P95", 0.95),
      ("P99", 0.99),
      ("P99.9", 0.999),
    ] {
    let (label, q) = item
    let rank = q * (latencies.length() - 1).to_double()
    let i = rank.to_int()
    let exact = latencies[i] +
      (latencies[i + 1] - latencies[i]) * (rank - i.to_double())
    let estimate = left.quantile(q) catch { _ => abort("quantile failed") }
    println("  \{label} exact=\{round2(exact)}, est=\{round2(estimate)}")
  }
  println(
    "  Centroids: \{left.centroid_count()}, payload: \{left.memory_bytes()} bytes",
  )
  println("")
  println("[6] Binary snapshot sizes (to_bytes)")
  println(
    "  HLL snapshot       : " + hll_a.to_bytes().length().to_string() + " B",
  )
  println(
    "  CMS snapshot       : " +
    hh.sketch().to_bytes().length().to_string() +
    " B",
  )
  println("  Bloom snapshot     : " + bf.to_bytes().length().to_string() + " B")
  println("  Cuckoo snapshot    : " + cf.to_bytes().length().to_string() + " B")
  println("  TDigest snapshot   : \{left.to_bytes().length()} B")
}
