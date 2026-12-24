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
) -> HeavyHitter raise CmsError {
  if k <= 0 {
    raise InvalidParameter("k must be > 0")
  }
  { k, sketch: CountMinSketch::new(width, depth), candidates: [], }
}

///|
/// Records `count` occurrences of `key` and updates the Top-K candidate table.
pub fn HeavyHitter::observe(
  self : HeavyHitter,
  key : String,
  count~ : UInt64 = 1UL,
) -> Unit {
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
  // Find the smallest candidate and replace it if `est` is strictly larger.
  let mut min_idx = 0
  let (_, init_min) = self.candidates[0]
  let mut min_val = init_min
  for i = 1; i < n; i = i + 1 {
    let (_, v) = self.candidates[i]
    if v < min_val {
      min_val = v
      min_idx = i
    }
  }
  if est > min_val {
    self.candidates[min_idx] = (key, est)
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
/// Returns the underlying `CountMinSketch` used for frequency estimation.
pub fn HeavyHitter::sketch(self : HeavyHitter) -> CountMinSketch {
  self.sketch
}
