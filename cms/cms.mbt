///|
const MAX_COUNT : UInt64 = 0xffffffffffffffffUL

///|
fn saturating_add(a : UInt64, b : UInt64) -> UInt64 {
  if b > MAX_COUNT - a {
    MAX_COUNT
  } else {
    a + b
  }
}

///|
/// Errors raised by `CountMinSketch` operations.
#derive(Eq, Debug)
pub suberror CmsError {
  InvalidParameter(String)
  DimensionMismatch(
    expected_width~ : Int32,
    actual_width~ : Int32,
    expected_depth~ : Int32,
    actual_depth~ : Int32,
  )
  SerializationError(String)
}

///|
/// Count-Min Sketch frequency estimator supporting standard updates and
/// conservative updates (reducing overestimation bias on skewed streams).
struct CountMinSketch {
  version : Int32
  width : Int32
  depth : Int32
  table : FixedArray[UInt64]
  mut total : UInt64
}

///|
let euler_e : Double = 2.718281828459045

///|
/// Creates a `CountMinSketch` with explicit table dimensions `width` × `depth`.
pub fn CountMinSketch::new(
  width : Int32,
  depth : Int32,
) -> CountMinSketch raise CmsError {
  // The v1/v2 header is 21 bytes and each counter takes 8 bytes.
  if width <= 0 || depth <= 0 || width > (2147483647 - 21) / 8 / depth {
    raise InvalidParameter("dimensions must be positive and fit in a snapshot")
  }
  {
    version: CMS_VERSION,
    width,
    depth,
    table: FixedArray::make(width * depth, 0UL),
    total: 0UL,
  }
}

///|
/// Creates a `CountMinSketch` using the standard CMS sizing formulas.
/// Deterministic row seeds do not guarantee statistical independence.
/// `width = ceil(e / epsilon)`, `depth = ceil(ln(1 / delta))`.
pub fn CountMinSketch::with_error_bounds(
  epsilon : Double,
  delta : Double,
) -> CountMinSketch raise CmsError {
  if !epsilon.is_finite() || epsilon <= 0.0 || epsilon >= 1.0 {
    raise InvalidParameter("epsilon must be strictly between 0 and 1")
  }
  if !delta.is_finite() || delta <= 0.0 || delta >= 1.0 {
    raise InvalidParameter("delta must be strictly between 0 and 1")
  }
  let columns = @double.ceil(euler_e / epsilon)
  if columns > 2147483647.0 {
    raise InvalidParameter("epsilon requires too many columns")
  }
  let w = columns.to_int()
  let d = @double.ceil(-@math.ln(delta)).to_int()
  CountMinSketch::new(if w < 1 { 1 } else { w }, if d < 1 { 1 } else { d })
}

///|
// Legacy snapshots need both original hashes. New sketches hash each row
// separately so matching two columns no longer determines every later row.
fn CountMinSketch::legacy_pair(
  self : CountMinSketch,
  data : Bytes,
) -> (UInt64, UInt64) {
  if self.version == 1 {
    @hash.hash_pair(data)
  } else {
    (0UL, 0UL)
  }
}

///|
fn CountMinSketch::column_index(
  self : CountMinSketch,
  row : Int32,
  data : Bytes,
  h1 : UInt64,
  h2 : UInt64,
) -> Int32 {
  let w = self.width.to_uint64()
  let hash = if self.version == 1 {
    h1 + row.to_uint64() * h2
  } else {
    @hash.hash_bytes(data, seed=0x243f6a8885a308d3UL + row.to_uint64())
  }
  (hash % w).to_int()
}

///|
/// Saturates counters and total at UInt64 maximum.
/// Adds `count` occurrences of `data` using standard Count-Min updates.
pub fn CountMinSketch::add_bytes(
  self : CountMinSketch,
  data : Bytes,
  count~ : UInt64 = 1UL,
) -> Unit {
  let (h1, h2) = self.legacy_pair(data)
  for r = 0; r < self.depth; r = r + 1 {
    let col = self.column_index(r, data, h1, h2)
    let pos = r * self.width + col
    self.table[pos] = saturating_add(self.table[pos], count)
  }
  self.total = saturating_add(self.total, count)
}

///|
/// Saturates counters and total at UInt64 maximum.
/// Adds `count` occurrences of UTF-8 string `s` using standard updates.
pub fn CountMinSketch::add_string(
  self : CountMinSketch,
  s : String,
  count~ : UInt64 = 1UL,
) -> Unit {
  self.add_bytes(@hash.encode_string(s), count~)
}

///|
/// Saturates counters and total at UInt64 maximum.
/// Adds `count` occurrences of `data` using Conservative Update:
/// only raises counters below `min_row_count + count`, lowering overestimation.
pub fn CountMinSketch::add_conservative_bytes(
  self : CountMinSketch,
  data : Bytes,
  count~ : UInt64 = 1UL,
) -> Unit {
  let (h1, h2) = self.legacy_pair(data)
  let mut min_val = 0xffffffffffffffffUL
  for r = 0; r < self.depth; r = r + 1 {
    let col = self.column_index(r, data, h1, h2)
    let v = self.table[r * self.width + col]
    if v < min_val {
      min_val = v
    }
  }
  let target = saturating_add(min_val, count)
  for r = 0; r < self.depth; r = r + 1 {
    let col = self.column_index(r, data, h1, h2)
    let pos = r * self.width + col
    if self.table[pos] < target {
      self.table[pos] = target
    }
  }
  self.total = saturating_add(self.total, count)
}

///|
/// Saturates counters and total at UInt64 maximum.
/// Adds `count` occurrences of UTF-8 string `s` using Conservative Update.
pub fn CountMinSketch::add_conservative_string(
  self : CountMinSketch,
  s : String,
  count~ : UInt64 = 1UL,
) -> Unit {
  self.add_conservative_bytes(@hash.encode_string(s), count~)
}

///|
/// Returns the estimated frequency of `data` (never underestimates).
pub fn CountMinSketch::estimate_bytes(
  self : CountMinSketch,
  data : Bytes,
) -> UInt64 {
  let (h1, h2) = self.legacy_pair(data)
  let mut min_val = 0xffffffffffffffffUL
  for r = 0; r < self.depth; r = r + 1 {
    let col = self.column_index(r, data, h1, h2)
    let v = self.table[r * self.width + col]
    if v < min_val {
      min_val = v
    }
  }
  min_val
}

///|
/// Returns the estimated frequency of UTF-8 string `s` (never underestimates).
pub fn CountMinSketch::estimate_string(
  self : CountMinSketch,
  s : String,
) -> UInt64 {
  self.estimate_bytes(@hash.encode_string(s))
}

///|
/// Total count accumulated across all updates.
pub fn CountMinSketch::total_count(self : CountMinSketch) -> UInt64 {
  self.total
}

///|
/// Number of counter columns per row.
pub fn CountMinSketch::width(self : CountMinSketch) -> Int32 {
  self.width
}

///|
/// Number of independent hash rows.
pub fn CountMinSketch::depth(self : CountMinSketch) -> Int32 {
  self.depth
}

///|
/// Clears all counters and resets total count to zero.
pub fn CountMinSketch::clear(self : CountMinSketch) -> Unit {
  let len = self.table.length()
  for i = 0; i < len; i = i + 1 {
    self.table[i] = 0UL
  }
  self.total = 0UL
}

///|
/// Raw counter-table byte size (`width * depth * 8`).
pub fn CountMinSketch::memory_bytes(self : CountMinSketch) -> Int32 {
  self.table.length() * 8
}

///|
/// Reject overflow before modifying the sketch. Each cell is at most total.
pub fn CountMinSketch::add_checked_bytes(
  self : CountMinSketch,
  data : Bytes,
  count~ : UInt64 = 1UL,
  conservative~ : Bool = false,
) -> Unit raise CmsError {
  if count > MAX_COUNT - self.total {
    raise InvalidParameter("count overflow")
  }
  if conservative {
    self.add_conservative_bytes(data, count~)
  } else {
    self.add_bytes(data, count~)
  }
}

///|
/// Checked UTF-8 update, optionally using conservative counters.
pub fn CountMinSketch::add_checked_string(
  self : CountMinSketch,
  key : String,
  count~ : UInt64 = 1UL,
  conservative~ : Bool = false,
) -> Unit raise CmsError {
  self.add_checked_bytes(@hash.encode_string(key), count~, conservative~)
}
