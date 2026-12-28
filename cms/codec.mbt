///|
const CMS_MAGIC : String = "MCMS"

///|
const CMS_VERSION : Int32 = 2

///|
/// Merges `other` into `self` by element-wise addition of counters.
/// Both sketches must share identical `width` and `depth`.
pub fn CountMinSketch::merge(
  self : CountMinSketch,
  other : CountMinSketch,
) -> Unit raise CmsError {
  if self.version != other.version {
    raise InvalidParameter("incompatible CMS hash versions")
  }
  if self.width != other.width || self.depth != other.depth {
    raise DimensionMismatch(
      expected_width=self.width,
      actual_width=other.width,
      expected_depth=self.depth,
      actual_depth=other.depth,
    )
  }
  // Every cell is bounded by its sketch total, including after restore.
  if other.total > MAX_COUNT - self.total {
    raise InvalidParameter("merged count overflow")
  }
  let len = self.width * self.depth
  for i = 0; i < len; i = i + 1 {
    self.table.put(i, self.table.get(i) + other.table.get(i))
  }
  self.total += other.total
}

///|
/// Serializes the sketch into a little-endian binary snapshot.
/// Format: 4-byte magic (`MCMS`) | 1-byte version | u32 width | u32 depth | u64 total | table[u64].
pub fn CountMinSketch::to_bytes(self : CountMinSketch) -> Bytes {
  let len = self.width * self.depth
  let buf = @buffer.Buffer(capacity=21 + len * 8)
  @hash.write_header(buf, CMS_MAGIC, self.version)
  @hash.write_u32_le(buf, self.width.reinterpret_as_uint())
  @hash.write_u32_le(buf, self.depth.reinterpret_as_uint())
  @hash.write_u64_le(buf, self.total)
  for i = 0; i < len; i = i + 1 {
    @hash.write_u64_le(buf, self.table.get(i))
  }
  buf.to_bytes()
}

///|
/// Restores a `CountMinSketch` from a binary snapshot produced by `to_bytes`.
pub fn CountMinSketch::from_bytes(
  data : Bytes,
  compact~ : Bool = false,
) -> CountMinSketch raise CmsError {
  let version = if data.length() >= 5 && data[4] == 1 { 1 } else { CMS_VERSION }
  let mut off = @hash.check_header(data, CMS_MAGIC, version) catch {
    e => raise SerializationError(e.to_string())
  }
  let width = (@hash.read_u32_le(data, off) catch {
    e => raise SerializationError(e.to_string())
  }).reinterpret_as_int()
  off += 4
  let depth = (@hash.read_u32_le(data, off) catch {
    e => raise SerializationError(e.to_string())
  }).reinterpret_as_int()
  off += 4
  let total = @hash.read_u64_le(data, off) catch {
    e => raise SerializationError(e.to_string())
  }
  off += 8
  if width <= 0 || depth <= 0 {
    raise SerializationError("width and depth must be > 0")
  }
  // Check against the actual payload before multiplying untrusted dimensions.
  let payload = data.length() - off
  let len = payload / 8
  if payload % 8 != 0 || len % width != 0 || len / width != depth {
    raise SerializationError("snapshot byte length mismatch")
  }
  let table = Counters::new(len, compact)
  for i = 0; i < len; i = i + 1 {
    let value = @hash.read_u64_le(data, off) catch {
      e => raise SerializationError(e.to_string())
    }
    if value > total {
      raise SerializationError("counter exceeds total count")
    }
    table.put(i, value)
    off += 8
  }
  {
    version,
    width,
    depth,
    table,
    total,
    positions: FixedArray::make(depth, 0),
  }
}
