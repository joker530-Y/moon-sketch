///|
const BLOOM_MAGIC : String = "MBFM"

///|
const BLOOM_VERSION : Int32 = 1

///|
/// Merges `other` into `self` using bitwise OR.
/// Both filters must share identical `bit_count` and `hash_count`.
pub fn BloomFilter::merge(
  self : BloomFilter,
  other : BloomFilter,
) -> Unit raise BloomError {
  if self.bit_count != other.bit_count || self.hash_count != other.hash_count {
    raise DimensionMismatch(
      expected_bits=self.bit_count,
      actual_bits=other.bit_count,
      expected_hashes=self.hash_count,
      actual_hashes=other.hash_count,
    )
  }
  let len = self.bits.length()
  for i = 0; i < len; i = i + 1 {
    self.bits[i] = self.bits[i] | other.bits[i]
  }
}

///|
/// Serializes the filter into a compact little-endian binary snapshot.
/// Format: 4-byte magic (`MBFM`) | 1-byte version | u32 bit_count | u32 hash_count | u32 word_count | words[u64].
pub fn BloomFilter::to_bytes(self : BloomFilter) -> Bytes {
  let word_count = self.bits.length() / 8
  let buf = @buffer.Buffer(capacity=17 + word_count * 8)
  @hash.write_header(buf, BLOOM_MAGIC, BLOOM_VERSION)
  @hash.write_u32_le(buf, self.bit_count.reinterpret_as_uint())
  @hash.write_u32_le(buf, self.hash_count.reinterpret_as_uint())
  @hash.write_u32_le(buf, word_count.reinterpret_as_uint())
  for byte in self.bits {
    buf.write_byte(byte)
  }
  buf.to_bytes()
}

///|
/// Restores a `BloomFilter` from a binary snapshot produced by `to_bytes`.
pub fn BloomFilter::from_bytes(data : Bytes) -> BloomFilter raise BloomError {
  let mut off = @hash.check_header(data, BLOOM_MAGIC, BLOOM_VERSION) catch {
    e => raise SerializationError(e.to_string())
  }
  let bit_count = (@hash.read_u32_le(data, off) catch {
    e => raise SerializationError(e.to_string())
  }).reinterpret_as_int()
  off += 4
  let hash_count = (@hash.read_u32_le(data, off) catch {
    e => raise SerializationError(e.to_string())
  }).reinterpret_as_int()
  off += 4
  let word_count = (@hash.read_u32_le(data, off) catch {
    e => raise SerializationError(e.to_string())
  }).reinterpret_as_int()
  off += 4
  if bit_count <= 0 || hash_count <= 0 {
    raise SerializationError("invalid bit_count or hash_count in header")
  }
  let expected_words = 1 + (bit_count - 1) / 64
  if word_count != expected_words {
    raise SerializationError("word_count does not match bit_count")
  }
  if off + word_count * 8 != data.length() {
    raise SerializationError("snapshot byte length mismatch")
  }
  // Keep 64-bit word alignment in MBFM v1, including zero padding.
  let bits = FixedArray::make(word_count * 8, (0 : Byte))
  for i in 0..<bits.length() {
    let remaining = bit_count - i * 8
    if remaining < 8 &&
      data[off + i].to_int() >> (if remaining > 0 { remaining } else { 0 }) != 0 {
      raise SerializationError("nonzero padding bits")
    }
    bits[i] = data[off + i]
  }
  { bit_count, hash_count, bits, }
}
