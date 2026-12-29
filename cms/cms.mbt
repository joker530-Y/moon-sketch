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
  positions : FixedArray[Int32]
  table : Counters
  mut total : UInt64
}

///|
let euler_e : Double = 2.718281828459045

///|
/// Explicit dimensions. compact=true uses two bytes per cell plus a sparse
/// UInt64 overflow map. It preserves estimates and the full-width wire format.
pub fn CountMinSketch::new(
  width : Int32,
  depth : Int32,
  compact~ : Bool = false,
) -> CountMinSketch raise CmsError {
  // The v1/v2 header is 21 bytes and each counter takes 8 bytes.
  if width <= 0 || depth <= 0 || width > (2147483647 - 21) / 8 / depth {
    raise InvalidParameter("dimensions must be positive and fit in a snapshot")
  }
  {
    version: CMS_VERSION,
    positions: FixedArray::make(depth, 0),
    width,
    depth,
    table: Counters::new(width * depth, compact),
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
  compact~ : Bool = false,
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
  CountMinSketch::new(
    if w < 1 {
      1
    } else {
      w
    },
    if d < 1 {
      1
    } else {
      d
    },
    compact~,
  )
}

///|
priv enum Key {
  Binary(Bytes)
  Text(String)
}

///|
// Compute the row positions once for both passes of a conservative
// update. Read-only estimates do not modify the scratch buffer.
fn CountMinSketch::legacy_pair(
  self : CountMinSketch,
  key : Key,
) -> (UInt64, UInt64) {
  if self.version != 1 {
    return (0UL, 0UL)
  }
  match key {
    Binary(b) => @hash.hash_pair(b)
    Text(s) => @hash.hash_pair_string(s)
  }
}

///|
fn CountMinSketch::position(
  self : CountMinSketch,
  row : Int32,
  key : Key,
  h1 : UInt64,
  h2 : UInt64,
) -> Int32 {
  let seed = 0x243f6a8885a308d3UL + row.to_uint64()
  // A power-of-two table only needs the low word. Preserve the
  // historical double-hash layout and full modulo for all other cases.
  if self.version != 1 && (self.width & (self.width - 1)) == 0 && key is Text(s) {
    let (lo, _) = @hash.hash_string_words(s, seed~)
    return row * self.width + (lo.reinterpret_as_int() & (self.width - 1))
  }
  let hash = if self.version == 1 {
    h1 + row.to_uint64() * h2
  } else {
    match key {
      Binary(b) => @hash.hash_bytes(b, seed~)
      Text(s) => @hash.hash_string(s, seed~)
    }
  }
  row * self.width + (hash % self.width.to_uint64()).to_int()
}

///|
fn CountMinSketch::update(
  self : CountMinSketch,
  key : Key,
  count : UInt64,
  conservative : Bool,
) -> Unit {
  let (h1, h2) = self.legacy_pair(key)
  let mut minimum = MAX_COUNT
  for row in 0..<self.depth {
    let pos = self.position(row, key, h1, h2)
    let old = self.table.get(pos)
    if conservative {
      self.positions[row] = pos
      if old < minimum {
        minimum = old
      }
    } else {
      self.table.put(pos, saturating_add(old, count))
    }
  }
  if conservative {
    let target = saturating_add(minimum, count)
    for pos in self.positions {
      if self.table.get(pos) < target {
        self.table.put(pos, target)
      }
    }
  }
  self.total = saturating_add(self.total, count)
}

///|
/// Saturates counters and total at UInt64 maximum.
/// Adds `count` occurrences of `data` using standard Count-Min updates.
pub fn CountMinSketch::add_bytes(
  self : CountMinSketch,
  data : Bytes,
  count~ : UInt64 = 1UL,
) -> Unit {
  self.update(Binary(data), count, false)
}

///|
/// Saturates counters and total at UInt64 maximum.
/// Adds `count` occurrences of UTF-8 string `s` using standard updates.
pub fn CountMinSketch::add_string(
  self : CountMinSketch,
  s : String,
  count~ : UInt64 = 1UL,
) -> Unit {
  self.update(Text(s), count, false)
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
  self.update(Binary(data), count, true)
}

///|
/// Saturates counters and total at UInt64 maximum.
/// Adds `count` occurrences of UTF-8 string `s` using Conservative Update.
pub fn CountMinSketch::add_conservative_string(
  self : CountMinSketch,
  s : String,
  count~ : UInt64 = 1UL,
) -> Unit {
  self.update(Text(s), count, true)
}

///|
/// Returns the estimated frequency of `data` (never underestimates).
pub fn CountMinSketch::estimate_bytes(
  self : CountMinSketch,
  data : Bytes,
) -> UInt64 {
  self.estimate(Binary(data))
}

///|
fn CountMinSketch::estimate(self : CountMinSketch, key : Key) -> UInt64 {
  let (h1, h2) = self.legacy_pair(key)
  let mut minimum = MAX_COUNT
  for row in 0..<self.depth {
    let value = self.table.get(self.position(row, key, h1, h2))
    if value < minimum {
      minimum = value
    }
  }
  minimum
}

///|
/// Returns the estimated frequency of UTF-8 string `s` (never underestimates).
pub fn CountMinSketch::estimate_string(
  self : CountMinSketch,
  s : String,
) -> UInt64 {
  self.estimate(Text(s))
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
  self.table.clear()
  self.total = 0UL
}

///|
/// Counter payload capped at Int32 max for compatibility. Use memory_bytes64 for large tables.
pub fn CountMinSketch::memory_bytes(self : CountMinSketch) -> Int32 {
  payload_int32(self.memory_bytes64())
}

///|
/// Exact logical counter bytes, including spill indices and counts, excluding allocator overhead.
pub fn CountMinSketch::memory_bytes64(self : CountMinSketch) -> Int64 {
  self.table.payload()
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
