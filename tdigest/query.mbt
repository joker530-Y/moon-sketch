///|
/// Logical bytes of lazy query indexes, separate from centroid payload and snapshots.
pub fn TDigest::query_index_bytes(self : TDigest) -> Int32 {
  let mut size = 0
  if self.counts is Some(a) {
    size += a.length() * 8
  }
  if self.masses is Some(a) {
    size += a.length() * 8
  }
  size
}

///|
fn TDigest::invalidate(self : TDigest) -> Unit {
  self.counts = None
  self.masses = None
  self.reads = 0
}

///|
// First query scans. Only allocate on a repeat with the same compressed
// points. Raw sample counts and sums of normalized weights must stay
// separate: changing the order of division changes rounding at gaps.
fn TDigest::prefix(self : TDigest, normalized : Bool) -> FixedArray[Double]? {
  let n = self.points.length()
  if n < 16 {
    return None
  }
  let cached = if normalized { self.masses } else { self.counts }
  if cached is Some(_) {
    return cached
  }
  let bit = if normalized { 2 } else { 1 }
  if (self.reads & bit) == 0 {
    self.reads = self.reads | bit
    return None
  }
  let a = FixedArray::make(n + 1, 0.0)
  for i, c in self.points {
    a[i + 1] = a[i] +
      (if normalized { c.weight() / self.total } else { c.weight() })
  }
  if normalized {
    self.masses = Some(a)
  } else {
    self.counts = Some(a)
  }
  Some(a)
}

///|
// No earlier centroid can cover the type-7 gap step or the requested
// rank. Start at the first inclusive upper bound, even on equal counts.
fn count_start(a : FixedArray[Double], target : Double) -> Int32 {
  let mut lo = 0
  let mut hi = a.length() - 1
  while lo < hi {
    let m = lo + (hi - lo) / 2
    if a[m + 1] < target {
      lo = m + 1
    } else {
      hi = m
    }
  }
  lo
}

///|
// Lower bound, so the existing tie scan sees every equal centroid.
fn TDigest::mean_start(self : TDigest, x : Double) -> Int32 {
  let mut lo = 0
  let mut hi = self.points.length()
  while lo < hi {
    let m = lo + (hi - lo) / 2
    if self.points[m].mean < x {
      lo = m + 1
    } else {
      hi = m
    }
  }
  lo
}
