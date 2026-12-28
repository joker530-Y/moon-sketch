///|
const CUCKOO_MAGIC : String = "MCKF"

///|
const CUCKOO_VERSION : Int32 = 1

///|
fn CuckooFilter::try_delete_bucket(
  self : CuckooFilter,
  bucket_idx : Int32,
  fp : UInt16,
) -> Bool {
  let base = bucket_idx * BUCKET_SIZE
  for s = 0; s < BUCKET_SIZE; s = s + 1 {
    if self.buckets[base + s] == fp {
      self.buckets[base + s] = (0 : UInt16)
      self.count -= 1
      return true
    }
  }
  false
}

///|
/// Removes one occurrence of `data` from the filter if present.
/// Returns `true` if a matching fingerprint was deleted.
/// Caller must only delete keys previously inserted to avoid false deletions.
pub fn CuckooFilter::delete_bytes(self : CuckooFilter, data : Bytes) -> Bool {
  let (fp, i1) = fingerprint_and_index(data, self.num_buckets)
  if self.try_delete_bucket(i1, fp) {
    return true
  }
  let i2 = alt_index(i1, fp, self.num_buckets)
  self.try_delete_bucket(i2, fp)
}

///|
/// Removes one occurrence of `s` from the filter if present.
pub fn CuckooFilter::delete_string(self : CuckooFilter, s : String) -> Bool {
  self.delete_bytes(@hash.encode_string(s))
}

///|
/// Serializes the filter into a little-endian binary snapshot.
/// Format: 4-byte magic (`MCKF`) | 1-byte version | u32 num_buckets | u32 count | slots[u16].
pub fn CuckooFilter::to_bytes(self : CuckooFilter) -> Bytes {
  let slots = self.buckets.length()
  let buf = @buffer.Buffer(capacity=13 + slots * 2)
  @hash.write_header(buf, CUCKOO_MAGIC, CUCKOO_VERSION)
  @hash.write_u32_le(buf, self.num_buckets.reinterpret_as_uint())
  @hash.write_u32_le(buf, self.count.reinterpret_as_uint())
  for i = 0; i < slots; i = i + 1 {
    let v = self.buckets[i].to_uint()
    buf.write_byte((v & 0xffU).to_byte())
    buf.write_byte(((v >> 8) & 0xffU).to_byte())
  }
  buf.to_bytes()
}

///|
/// Restores a `CuckooFilter` from a binary snapshot produced by `to_bytes`.
pub fn CuckooFilter::from_bytes(data : Bytes) -> CuckooFilter raise CuckooError {
  let mut off = @hash.check_header(data, CUCKOO_MAGIC, CUCKOO_VERSION) catch {
    e => raise SerializationError(e.to_string())
  }
  let num_buckets = (@hash.read_u32_le(data, off) catch {
    e => raise SerializationError(e.to_string())
  }).reinterpret_as_int()
  off += 4
  let count = (@hash.read_u32_le(data, off) catch {
    e => raise SerializationError(e.to_string())
  }).reinterpret_as_int()
  off += 4
  if num_buckets < 2 || (num_buckets & (num_buckets - 1)) != 0 {
    raise SerializationError("num_buckets must be a power of two >= 2")
  }
  let payload = data.length() - off
  let slots = payload / 2
  if payload % (2 * BUCKET_SIZE) != 0 || slots / BUCKET_SIZE != num_buckets {
    raise SerializationError("snapshot byte length mismatch")
  }
  let buckets = FixedArray::make(slots, (0 : UInt16))
  let mut actual_count = 0
  for i = 0; i < slots; i = i + 1 {
    let lo = data[off].to_uint()
    let hi = data[off + 1].to_uint()
    let fp = (lo | (hi << 8)).to_uint16()
    buckets[i] = fp
    if fp != (0 : UInt16) {
      actual_count += 1
    }
    off += 2
  }
  if actual_count != count {
    raise SerializationError("header count does not match occupied slots")
  }
  { num_buckets, buckets, count, rng_state: 0x243f6a8885a308d3UL, }
}
