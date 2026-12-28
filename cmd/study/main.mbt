// Thin JS benchmark bridge. Keep mutable MoonBit values opaque to the runner.

///|
#export_name("bloom_new")
pub fn bloom_new(n : Int32) -> @bloom.BloomFilter {
  @bloom.BloomFilter::new(n, 0.01) catch {
    _ => abort("bloom init")
  }
}

///|
#export_name("bloom_add")
pub fn bloom_add(s : @bloom.BloomFilter, x : String) -> Unit {
  s.add_string(x)
}

///|
#export_name("bloom_query")
pub fn bloom_query(s : @bloom.BloomFilter, x : String) -> Bool {
  s.contains_string(x)
}

///|
#export_name("bloom_payload")
pub fn bloom_payload(s : @bloom.BloomFilter) -> Int32 {
  s.memory_bytes()
}

///|
#export_name("bloom_snapshot")
pub fn bloom_snapshot(s : @bloom.BloomFilter) -> Int32 {
  s.to_bytes().length()
}

///|
#export_name("bloom_merge")
pub fn bloom_merge(s : @bloom.BloomFilter, other : @bloom.BloomFilter) -> Unit {
  s.merge(other) catch {
    _ => abort("merge failed")
  }
}

///|
#export_name("cuckoo_new")
pub fn cuckoo_new(n : Int32) -> @cuckoo.CuckooFilter {
  @cuckoo.CuckooFilter::new(n + n / 4) catch {
    _ => abort("cuckoo init")
  }
}

///|
#export_name("cuckoo_add")
pub fn cuckoo_add(s : @cuckoo.CuckooFilter, x : String) -> Bool {
  s.insert_string(x)
}

///|
#export_name("cuckoo_query")
pub fn cuckoo_query(s : @cuckoo.CuckooFilter, x : String) -> Bool {
  s.contains_string(x)
}

///|
#export_name("cuckoo_payload")
pub fn cuckoo_payload(s : @cuckoo.CuckooFilter) -> Int32 {
  s.memory_bytes()
}

///|
#export_name("cuckoo_snapshot")
pub fn cuckoo_snapshot(s : @cuckoo.CuckooFilter) -> Int32 {
  s.to_bytes().length()
}

///|
#export_name("hll_new")
pub fn hll_new() -> @hll.HyperLogLog {
  @hll.HyperLogLog::new(12) catch {
    _ => abort("hll init")
  }
}

///|
#export_name("hll_add")
pub fn hll_add(s : @hll.HyperLogLog, x : String) -> Unit {
  s.add_string(x)
}

///|
#export_name("hll_query")
pub fn hll_query(s : @hll.HyperLogLog) -> Double {
  s.count()
}

///|
#export_name("hll_payload")
pub fn hll_payload(s : @hll.HyperLogLog) -> Int32 {
  s.memory_bytes()
}

///|
#export_name("hll_snapshot")
pub fn hll_snapshot(s : @hll.HyperLogLog) -> Int32 {
  s.to_bytes().length()
}

///|
#export_name("hll_merge")
pub fn hll_merge(s : @hll.HyperLogLog, other : @hll.HyperLogLog) -> Unit {
  s.merge(other) catch {
    _ => abort("merge failed")
  }
}

///|
#export_name("cms_new")
pub fn cms_new(width : Int32, compact : Bool) -> @cms.CountMinSketch {
  @cms.CountMinSketch::new(width, 4, compact~) catch {
    _ => abort("cms init")
  }
}

///|
#export_name("cms_add")
pub fn cms_add(s : @cms.CountMinSketch, x : String) -> Unit {
  s.add_conservative_string(x)
}

///|
#export_name("cms_query")
pub fn cms_query(s : @cms.CountMinSketch, x : String) -> Double {
  s.estimate_string(x).to_double()
}

///|
#export_name("cms_payload")
pub fn cms_payload(s : @cms.CountMinSketch) -> Int32 {
  s.memory_bytes()
}

///|
#export_name("cms_snapshot")
pub fn cms_snapshot(s : @cms.CountMinSketch) -> Int32 {
  s.to_bytes().length()
}

///|
#export_name("cms_merge")
pub fn cms_merge(s : @cms.CountMinSketch, other : @cms.CountMinSketch) -> Unit {
  s.merge(other) catch {
    _ => abort("merge failed")
  }
}

///|
#export_name("digest_new")
pub fn digest_new() -> @tdigest.TDigest {
  @tdigest.TDigest::new() catch {
    _ => abort("digest init")
  }
}

///|
#export_name("digest_add")
pub fn digest_add(s : @tdigest.TDigest, x : Double) -> Unit {
  s.add(x) catch {
    _ => abort("invalid sample")
  }
}

///|
#export_name("digest_query")
pub fn digest_query(s : @tdigest.TDigest, q : Double) -> Double {
  s.quantile(q) catch {
    _ => abort("invalid quantile")
  }
}

///|
#export_name("digest_payload")
pub fn digest_payload(s : @tdigest.TDigest) -> Int32 {
  s.memory_bytes()
}

///|
#export_name("digest_index_bytes")
pub fn digest_index_bytes(s : @tdigest.TDigest) -> Int32 {
  s.query_index_bytes()
}

///|
#export_name("digest_snapshot")
pub fn digest_snapshot(s : @tdigest.TDigest) -> Int32 {
  s.to_bytes().length()
}

///|
#export_name("digest_merge")
pub fn digest_merge(s : @tdigest.TDigest, other : @tdigest.TDigest) -> Unit {
  s.merge(other) catch {
    _ => abort("merge failed")
  }
}

///|
#export_name("digest_flush")
pub fn digest_flush(s : @tdigest.TDigest) -> Unit {
  s.compress()
}

///|
#export_name("digest_cdf")
pub fn digest_cdf(s : @tdigest.TDigest, x : Double) -> Double {
  s.cdf(x) catch {
    _ => abort("empty digest")
  }
}

///|
#export_name("top_new")
pub fn top_new(width : Int32, compact : Bool) -> @cms.HeavyHitter {
  @cms.HeavyHitter::new(10, width, 4, compact~) catch {
    _ => abort("tracker init")
  }
}

///|
#export_name("top_add")
pub fn top_add(s : @cms.HeavyHitter, x : String) -> Unit {
  s.observe(x)
}

///|
#export_name("top_key")
pub fn top_key(s : @cms.HeavyHitter, i : Int32) -> String {
  let (key, _) = s.top_k()[i]
  key
}
