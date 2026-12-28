///|
/// Bounded Top-K heavy-hitter tracker backed by a `CountMinSketch`
/// with conservative updates and a small replacement candidate table.
struct HeavyHitter {
  k : Int32
  sketch : CountMinSketch
  candidates : Array[(String, UInt64)]
}

///|
/// Creates a `HeavyHitter` tracker maintaining up to `k` hottest keys.
pub fn HeavyHitter::new(
  k : Int32,
  width : Int32,
  depth : Int32,
  compact~ : Bool = false,
) -> HeavyHitter raise CmsError {
  if k <= 0 {
    raise InvalidParameter("k must be > 0")
  }
  { k, sketch: CountMinSketch::new(width, depth, compact~), candidates: [], }
}

///|
/// Records `count` occurrences of `key` and updates the Top-K candidate table.
pub fn HeavyHitter::observe(
  self : HeavyHitter,
  key : String,
  count~ : UInt64 = 1UL,
) -> Unit {
  if count == 0UL {
    return
  }
  self.sketch.add_conservative_string(key, count~)
  let est = self.sketch.estimate_string(key)
  let n = self.candidates.length()
  for i = 0; i < n; i = i + 1 {
    let (existing_key, _) = self.candidates[i]
    if existing_key == key {
      self.candidates[i] = (key, est)
      return
    }
  }
  if n < self.k {
    self.candidates.push((key, est))
    return
  }
  // Estimates only grow. Cached counts are lower bounds, so refresh
  // candidates only if they could lose to the current best replacement.
  let mut victim = -1
  let mut smallest = est
  for i in 0..<n {
    let (name, cached) = self.candidates[i]
    if cached < smallest {
      let actual = self.sketch.estimate_string(name)
      self.candidates[i] = (name, actual)
      if actual < smallest {
        smallest = actual
        victim = i
      }
    }
  }
  if victim >= 0 {
    self.candidates[victim] = (key, est)
  }
}

///|
/// Returns the tracked Top-K `(key, estimated_count)` pairs sorted descending.
pub fn HeavyHitter::top_k(self : HeavyHitter) -> Array[(String, UInt64)] {
  let out : Array[(String, UInt64)] = []
  for i = 0; i < self.candidates.length(); i = i + 1 {
    let (key, _) = self.candidates[i]
    out.push((key, self.sketch.estimate_string(key)))
  }
  // Simple insertion sort (k is bounded and small).
  for i = 1; i < out.length(); i = i + 1 {
    let cur = out[i]
    let (_, cur_val) = cur
    let mut j = i - 1
    while j >= 0 {
      let (_, prev_val) = out[j]
      if prev_val < cur_val {
        out[j + 1] = out[j]
        j -= 1
      } else {
        break
      }
    }
    out[j + 1] = cur
  }
  out
}

///|
/// Reset both the counters and the candidate set.
pub fn HeavyHitter::clear(self : HeavyHitter) -> Unit {
  self.sketch.clear()
  self.candidates.clear()
}

///|
/// Returns an independent copy. Use clear() on the tracker to reset it.
pub fn HeavyHitter::sketch(self : HeavyHitter) -> CountMinSketch {
  let s = self.sketch
  { ..s, table: s.table.copy(), positions: s.positions.copy(), }
}
