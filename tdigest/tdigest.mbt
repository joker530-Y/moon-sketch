///|
#derive(Eq, Debug)
pub suberror TDigestError {
  InvalidParameter(String)
  EmptyDigest
  SerializationError(String)
}

///|
priv struct Centroid {
  mean : Double
  // Valid weights are strictly positive. Keep the atom tag in the sign
  // internally and encode the separate v2+ flag on the wire as before.
  signed_mass : Double
}

///|
fn centroid(mean : Double, weight : Double, atom : Bool) -> Centroid {
  { mean, signed_mass: if atom { -weight } else { weight }, }
}

///|
fn Centroid::weight(self : Centroid) -> Double {
  self.signed_mass.abs()
}

///|
fn Centroid::atom(self : Centroid) -> Bool {
  self.signed_mass < 0.0
}

///|
/// Weighted streaming quantiles. Larger compression retains more centroids.
struct TDigest {
  compression : Double
  // Old bytes do not distinguish P2.2 mid-ranks from P2.2.1 gaps.
  mut wire : Int32
  mut span : Double
  p221_gaps : Bool
  mut frequencies : Bool
  mut points : Array[Centroid]
  mut counts : FixedArray[Double]?
  mut masses : FixedArray[Double]?
  mut reads : Int32
  mut pending : Int32
  mut total : Double
  mut low : Double
  mut high : Double
}

///|
pub fn TDigest::new(
  compression~ : Double = 100.0,
) -> TDigest raise TDigestError {
  if !compression.is_finite() || compression < 10.0 {
    raise InvalidParameter("compression must be finite and >= 10")
  }
  {
    compression,
    wire: 4,
    span: 0.0,
    p221_gaps: false,
    frequencies: true,
    points: [],
    counts: None,
    masses: None,
    reads: 0,
    pending: 0,
    total: 0.0,
    low: 0.0,
    high: 0.0,
  }
}

///|
pub fn TDigest::clear(self : TDigest) -> Unit {
  if self.reads != 0 {
    self.invalidate()
  }
  self.wire = 4
  self.frequencies = true
  self.points = []
  self.pending = 0
  self.total = 0.0
  self.low = 0.0
  self.high = 0.0
}

///|
pub fn TDigest::total_weight(self : TDigest) -> Double {
  self.total
}

///|
pub fn TDigest::min(self : TDigest) -> Double raise TDigestError {
  if self.total == 0.0 {
    raise EmptyDigest
  }
  self.low
}

///|
pub fn TDigest::max(self : TDigest) -> Double raise TDigestError {
  if self.total == 0.0 {
    raise EmptyDigest
  }
  self.high
}

///|
// A rounded-away operand would still enter the centroid array. Its sum
// could then overflow on restore when sorted in a different order.
fn valid_sum(a : Double, b : Double, total : Double) -> Bool {
  total.is_finite() && total > a && (a == 0.0 || total > b)
}

///|
pub fn TDigest::add(
  self : TDigest,
  value : Double,
  weight~ : Double = 1.0,
) -> Unit raise TDigestError {
  let total = self.total + weight
  if !value.is_finite() || !valid_sum(self.total, weight, total) {
    raise InvalidParameter(
      "expected a finite value and a representable positive weight increment",
    )
  }
  if self.reads != 0 {
    self.invalidate()
  }
  self.wire = 4
  if self.total == 0.0 || value < self.low {
    self.low = value
  }
  if self.total == 0.0 || value > self.high {
    self.high = value
  }
  if weight.trunc() != weight {
    self.frequencies = false
  }
  self.total = total
  self.points.push(
    centroid(value, weight, weight >= 2.0 && weight.trunc() == weight),
  )
  self.pending += 1
  if self.pending.to_double() >= self.compression * 8.0 {
    self.compress()
  }
}

///|
/// Two doubles and one logical point-mass flag per centroid, including pending samples, excluding allocator overhead.
pub fn TDigest::memory_bytes(self : TDigest) -> Int32 {
  self.points.length() * 17
}

///|
/// Number of centroids after flushing buffered observations.
pub fn TDigest::centroid_count(self : TDigest) -> Int32 {
  self.compress()
  self.points.length()
}

// Avoid overflowing b-a when endpoints have opposite signs.

///|
fn interpolate(a : Double, b : Double, t : Double) -> Double {
  if t <= 0.0 {
    return a
  }
  if t >= 1.0 {
    return b
  }
  if a < 0.0 && b > 0.0 {
    a * (1.0 - t) + b * t
  } else {
    a + (b - a) * t
  }
}

// Invert k(q) = delta * asin(2q - 1) / (2*pi) at k(left) + 1.
// Clamp before sin so the final interval cannot fold back.

///|
fn limit(left : Double, delta : Double) -> Double {
  let angle = @math.asin(2.0 * left.clamp(min=0.0, max=1.0) - 1.0) +
    2.0 * @math.PI / delta
  let k1 = if angle >= @math.PI / 2.0 {
    1.0
  } else {
    (@math.sin(angle) + 1.0) / 2.0
  }
  k1
}

///|
fn tail_limit(left : Double, delta : Double) -> Double {
  // Also bound the fraction of remaining tail mass in one centroid.
  // The floor keeps the number of intervals finite at both endpoints.
  let tail = if left < 0.5 { left } else { 1.0 - left }
  left + (tail + 1.0 / (delta * delta)) * 20.0 / delta
}

///|
// v4 excludes a dominant jump from the scale, even when a remote
// cluster arrives first. Cache the post-compression scale for queries.
// Scale before subtracting so opposite finite endpoints cannot overflow.
fn TDigest::gap_threshold(self : TDigest) -> Double {
  let n = self.points.length()
  if n < 4 {
    return 0.0
  }
  if self.wire < 3 {
    return (self.high - self.low) * 0.05
  }
  let trim = (n / 40).clamp(min=1, max=4)
  let span = self.points[n - 1 - trim].mean * 0.05 -
    self.points[trim].mean * 0.05
  if self.wire >= 4 && span > 0.0 {
    // Only a jump crossing the midpoint can exceed half the range.
    // Use the wider remaining cluster to avoid magnifying tiny gaps.
    let low = self.points[trim].mean
    let high = self.points[n - 1 - trim].mean
    let i = self.mean_start(low * 0.5 + high * 0.5)
    if i > trim && i < n - trim {
      let a = self.points[i - 1].mean
      let b = self.points[i].mean
      if b - a > 10.0 * span {
        let left = a * 0.05 - low * 0.05
        let right = high * 0.05 - b * 0.05
        return if left > right { left } else { right }
      }
    }
  }
  span
}

///|
fn TDigest::gap_before(self : TDigest, i : Int32, span : Double) -> Bool {
  let n = self.points.length()
  if i == 0 || n < 4 || (self.wire < 3 && !self.p221_gaps) {
    return false
  }
  let a = self.points[i - 1].mean
  let b = self.points[i].mean
  let gap = b - a
  if gap <= span {
    return false
  }
  let prev = if i > 1 { self.points[i - 2].mean } else { self.low }
  let next = if i + 1 < self.points.length() {
    self.points[i + 1].mean
  } else {
    self.high
  }
  gap > 16.0 * (a - prev) && gap > 16.0 * (next - b)
}

///|
// sort_by can reorder equal means with different weights. Preserve its
// exact input order for ties, including those in a restored prefix.
fn TDigest::sort_incremental(self : TDigest) -> Bool {
  let start = self.points.length() - self.pending
  if self.pending > start / 2 {
    return false
  }
  for i in 1..<start {
    if self.points[i - 1].mean == self.points[i].mean {
      return false
    }
  }
  if self.pending == 1 {
    let last = self.points.pop().unwrap()
    let pos = self.mean_start(last.mean)
    if pos < start && self.points[pos].mean == last.mean {
      self.points.push(last)
      return false
    }
    self.points.insert(pos, last)
    return true
  }
  let batch = self.points[start:].to_owned()
  batch.sort_by(fn(a, b) { a.mean.compare(b.mean) })
  for i in 1..<batch.length() {
    if batch[i - 1].mean == batch[i].mean {
      return false
    }
  }
  let merged = Array(capacity=self.points.length())
  let mut i = 0
  for c in batch {
    while i < start && self.points[i].mean < c.mean {
      merged.push(self.points[i])
      i += 1
    }
    if i < start && self.points[i].mean == c.mean {
      return false
    }
    merged.push(c)
  }
  for j in i..<start {
    merged.push(self.points[j])
  }
  self.points = merged
  true
}

///|
/// Sort and greedily merge adjacent observations subject to the K1 scale.
/// A pre-weighted observation is indivisible even if it exceeds one interval.
pub fn TDigest::compress(self : TDigest) -> Unit {
  if self.pending == 0 {
    return
  }
  // An incremental merge succeeds only when all means are distinct.
  let mut n = self.points.length()
  if !self.sort_incremental() {
    self.points.sort_by(fn(a, b) { a.mean.compare(b.mean) })
    // Even after the histogram spills, fold equal unit samples and
    // known integer atoms before K1 can mix them with adjacent values.
    // A non-atomic multi-sample centroid is not evidence of a tie.
    n = 0
    for i, c in self.points {
      if n > 0 &&
        self.points[n - 1].mean == c.mean &&
        (c.atom() || c.weight() == 1.0) &&
        (self.points[n - 1].atom() || self.points[n - 1].weight() == 1.0) {
        self.points[n - 1] = centroid(
          c.mean,
          self.points[n - 1].weight() + c.weight(),
          true,
        )
      } else {
        if n != i {
          self.points[n] = c
        }
        n += 1
      }
    }
    if n < self.points.length() {
      self.points = self.points[:n].to_owned()
    }
  }
  if self.frequencies && n.to_double() <= self.compression {
    self.pending = 0
    return
  }
  self.frequencies = false
  // Leave room for one append without overallocating after a batch.
  let out = Array(capacity=if self.pending < n { n + 1 } else { 0 })
  let mut current = self.points[0]
  let mut before = 0.0
  let mut end = tail_limit(0.0, self.compression)
  let mut checked = false
  // Retain the observations immediately on either side as anchors.
  // Sliding the window evaluates each candidate gap just once.
  let threshold = self.gap_threshold()
  // At most compression atoms can occupy this much mass.
  let heavy = self.total / self.compression
  let mut previous_gap = false
  let mut gap = self.points.length() > 1 && self.gap_before(1, threshold)
  for i in 1..<self.points.length() {
    let next_gap = i + 1 < self.points.length() &&
      self.gap_before(i + 1, threshold)
    let protected_edge = previous_gap || gap || next_gap
    previous_gap = gap
    gap = next_gap
    let next = self.points[i]
    let weight = current.weight() + next.weight()
    let right = (before + weight) / self.total
    // A failed tail cap makes evaluation of asin and sin unnecessary.
    // Reuse the exact minimum for all later candidates in this interval.
    if !checked && right <= end {
      let k1 = limit(before / self.total, self.compression)
      if k1 < end {
        end = k1
      }
      checked = true
    }
    if right <= end &&
      weight.is_finite() &&
      !protected_edge &&
      !(current.atom() && current.weight() >= heavy) &&
      !(next.atom() && next.weight() >= heavy) {
      current = centroid(
        interpolate(current.mean, next.mean, next.weight() / weight),
        weight,
        current.mean == next.mean && current.atom() && next.atom(),
      )
    } else {
      out.push(current)
      before += current.weight()
      end = tail_limit(before / self.total, self.compression)
      checked = false
      current = next
    }
  }
  out.push(current)
  if self.pending >= out.length() {
    out.shrink_to_fit()
  }
  self.points = out
  self.span = self.gap_threshold()
  self.pending = 0
}

///|
/// Use expanded-sample type 7 for exact frequencies. In compressed mode
/// interpolate between centroid mid-ranks, preserving repeated point masses.
/// Empty digests raise EmptyDigest.
pub fn TDigest::quantile(
  self : TDigest,
  q : Double,
) -> Double raise TDigestError {
  if !(q >= 0.0 && q <= 1.0) {
    raise InvalidParameter("q must be in [0,1]")
  }
  if self.total == 0.0 {
    raise EmptyDigest
  }
  if q == 0.0 {
    return self.low
  }
  if q == 1.0 {
    return self.high
  }
  self.compress()
  if self.frequencies {
    // Type 7 interpolation on the expanded sample, without materializing it.
    let target = q * (self.total - 1.0)
    let mut before = 0.0
    for i, c in self.points {
      let last = before + c.weight() - 1.0
      if target <= last || i + 1 == self.points.length() {
        return c.mean
      }
      if target < last + 1.0 {
        return interpolate(c.mean, self.points[i + 1].mean, target - last)
      }
      before += c.weight()
    }
  }
  // Below twice the smallest normal double even the midpoint can
  // underflow. Normalize first while retaining raw counts at ordinary scales.
  if self.wire < 3 ||
    self.total < 4.450147717014403e-308 ||
    q * self.total == 0.0 {
    return self.normalized_quantile(q)
  }
  let position = q * self.total
  let mut rank = 0.0
  let mut value = self.low
  // Keep sample counts unnormalized until the comparison. Summing w/total
  // can move an exact boundary to the other side of a point mass.
  let target = q * (self.total - 1.0)
  let mut count = 0.0
  let mut start = 0
  if self.prefix(false) is Some(a) {
    start = count_start(a, target)
    count = a[start]
    if start > 0 {
      let prev = self.points[start - 1]
      rank = if prev.atom() {
        count
      } else {
        a[start - 1] + prev.weight() * 0.5
      }
      value = prev.mean
    }
  }
  for i in start..<self.points.length() {
    let c = self.points[i]
    let mass = count
    count += c.weight()
    // The two nearest samples straddle a gap even when one is an atom.
    if target >= count - 1.0 &&
      target <= count &&
      i + 1 < self.points.length() &&
      c.weight() >= 1.0 &&
      self.points[i + 1].weight() >= 1.0 &&
      self.gap_before(i + 1, self.span) {
      return interpolate(
        c.mean,
        self.points[i + 1].mean,
        target - (count - 1.0),
      )
    }
    let mid = mass + c.weight() * 0.5
    let left = if c.atom() { mass } else { mid }
    if position <= left {
      if self.gap_before(i, self.span) {
        return if position < mass { value } else { c.mean }
      }
      return interpolate(value, c.mean, (position - rank) / (left - rank))
    }
    rank = if c.atom() { count } else { mid }
    if position <= rank {
      return c.mean
    }
    value = c.mean
  }
  interpolate(value, self.high, (position - rank) / (self.total - rank))
}

///|
// Preserve the normalized accumulation order of the original reader.
fn TDigest::normalized_quantile(self : TDigest, q : Double) -> Double {
  let mut rank = 0.0
  let mut value = self.low
  let target = q * (self.total - 1.0)
  let mut mass = 0.0
  for i, c in self.points {
    let w = c.weight() / self.total
    let mid = mass + w * 0.5
    let left = if c.atom() { mass } else { mid }
    if q <= left {
      if self.gap_before(i, self.span) {
        if self.total > 1.0 &&
          !c.atom() &&
          !self.points[i - 1].atom() &&
          self.points[i - 1].weight() >= 1.0 &&
          c.weight() >= 1.0 {
          return interpolate(value, c.mean, target - (mass * self.total - 1.0))
        }
        return if q < mass { value } else { c.mean }
      }
      return interpolate(value, c.mean, (q - rank) / (left - rank))
    }
    rank = if c.atom() { mass + w } else { mid }
    if q <= rank {
      return c.mean
    }
    value = c.mean
    mass += w
  }
  interpolate(value, self.high, (q - rank) / (1.0 - rank))
}

///|
fn fraction(x : Double, a : Double, b : Double) -> Double {
  if (b - a).is_inf() {
    (x * 0.5 - a * 0.5) / (b * 0.5 - a * 0.5)
  } else {
    (x - a) / (b - a)
  }
}

///|
/// Interpolated rank. Ties receive half their mass.
pub fn TDigest::cdf(self : TDigest, x : Double) -> Double raise TDigestError {
  if x.is_nan() {
    raise InvalidParameter("x cannot be NaN")
  }
  if self.total == 0.0 {
    raise EmptyDigest
  }
  if x < self.low {
    return 0.0
  }
  if x > self.high {
    return 1.0
  }
  if self.low == self.high {
    return 0.5
  }
  self.compress()
  if self.frequencies {
    let mut below = 0.0
    for c in self.points {
      if x < c.mean {
        break
      }
      if x == c.mean {
        return (below + c.weight() * 0.5) / self.total
      }
      below += c.weight()
    }
    return below / self.total
  }
  let mut mass = 0.0
  let mut rank = 0.0
  let mut value = self.low
  let mut start = 0
  if self.prefix(true) is Some(a) {
    start = self.mean_start(x)
    mass = a[start]
    if start > 0 {
      let prev = self.points[start - 1]
      rank = if prev.atom() {
        mass
      } else {
        a[start - 1] + prev.weight() / self.total * 0.5
      }
      value = prev.mean
    }
  }
  for i in start..<self.points.length() {
    let c = self.points[i]
    let w = c.weight() / self.total
    let mid = mass + w * 0.5
    if x == c.mean {
      let mut tied = w
      for j in (i + 1)..<self.points.length() {
        if self.points[j].mean != x {
          break
        }
        tied += self.points[j].weight() / self.total
      }
      return (mass + tied * 0.5).clamp(min=0.0, max=1.0)
    }
    if x < c.mean {
      if self.gap_before(i, self.span) {
        return mass.clamp(min=0.0, max=1.0)
      }
      let left = if c.atom() { mass } else { mid }
      return interpolate(rank, left, fraction(x, value, c.mean)).clamp(
        min=0.0,
        max=1.0,
      )
    }
    rank = if c.atom() { mass + w } else { mid }
    value = c.mean
    mass += w
  }
  interpolate(rank, 1.0, fraction(x, value, self.high)).clamp(min=0.0, max=1.0)
}

///|
/// Combine summaries at the receiver's compression, preserving the source.
/// Merging is approximate and order dependent. Self-merge doubles the mass.
pub fn TDigest::merge(
  self : TDigest,
  other : TDigest,
) -> Unit raise TDigestError {
  if other.total == 0.0 {
    return
  }
  let total = self.total + other.total
  if !valid_sum(self.total, other.total, total) {
    raise InvalidParameter("weight overflow or lost increment")
  }
  if self.reads != 0 {
    self.invalidate()
  }
  self.wire = 4
  if self.total == 0.0 || other.low < self.low {
    self.low = other.low
  }
  if self.total == 0.0 || other.high > self.high {
    self.high = other.high
  }
  self.frequencies = self.frequencies && other.frequencies
  let n = other.points.length()
  for i in 0..<n {
    self.points.push(other.points[i])
  }
  self.total = total
  self.pending += n
  self.compress()
}
