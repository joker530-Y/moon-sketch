///|
/// Errors raised by `BloomFilter` operations.
#derive(Eq, Debug)
pub suberror BloomError {
  InvalidParameter(String)
  DimensionMismatch(
    expected_bits~ : Int32,
    actual_bits~ : Int32,
    expected_hashes~ : Int32,
    actual_hashes~ : Int32,
  )
  SerializationError(String)
}

///|
/// Space-efficient probabilistic set supporting fast membership queries
/// with zero false negatives and tunable false-positive rate.
struct BloomFilter {
  bit_count : Int32
  hash_count : Int32
  bits : FixedArray[Byte]
}

///|
let ln2 : Double = 0.6931471805599453

///|
let ln2_sq : Double = 0.4804530139182014

///|
/// Returns zero if the size cannot be represented.
/// Computes optimal bit count `m = ceil(-n * ln(p) / (ln 2)^2)`.
pub fn optimal_bit_count(expected_items : Int32, fp_rate : Double) -> Int32 {
  let n = expected_items.to_double()
  let bits = @double.ceil(-(n * @math.ln(fp_rate)) / ln2_sq)
  if !bits.is_finite() || bits > 2147483647.0 {
    return 0
  }
  let m = bits.to_int()
  if m < 64 {
    64
  } else {
    m
  }
}

///|
/// Computes optimal hash count `k = max(1, round((m / n) * ln 2))`.
pub fn optimal_hash_count(bit_count : Int32, expected_items : Int32) -> Int32 {
  let k = @double.round(
    bit_count.to_double() / expected_items.to_double() * ln2,
  ).to_int()
  if k < 1 {
    1
  } else {
    k
  }
}

///|
/// Creates a `BloomFilter` sized for `expected_items` and target `fp_rate` in `(0, 1)`.
pub fn BloomFilter::new(
  expected_items : Int32,
  fp_rate : Double,
) -> BloomFilter raise BloomError {
  if expected_items <= 0 {
    raise InvalidParameter("expected_items must be > 0")
  }
  if !fp_rate.is_finite() || fp_rate <= 0.0 || fp_rate >= 1.0 {
    raise InvalidParameter("fp_rate must be strictly between 0 and 1")
  }
  let m = optimal_bit_count(expected_items, fp_rate)
  if m == 0 {
    raise InvalidParameter("requested bit count exceeds Int32")
  }
  let k = optimal_hash_count(m, expected_items)
  BloomFilter::with_params(m, k)
}

///|
/// Creates a `BloomFilter` with explicit `bit_count` and `hash_count`.
pub fn BloomFilter::with_params(
  bit_count : Int32,
  hash_count : Int32,
) -> BloomFilter raise BloomError {
  if bit_count <= 0 {
    raise InvalidParameter("bit_count must be > 0")
  }
  if hash_count <= 0 {
    raise InvalidParameter("hash_count must be > 0")
  }
  let word_count = 1 + (bit_count - 1) / 64
  { bit_count, hash_count, bits: FixedArray::make(word_count * 8, 0), }
}

///|
fn BloomFilter::set_bit(self : BloomFilter, index : Int32) -> Unit {
  let byte_idx = index / 8
  let bit_idx = index % 8
  self.bits[byte_idx] = self.bits[byte_idx] | (1 << bit_idx).to_byte()
}

///|
fn BloomFilter::get_bit(self : BloomFilter, index : Int32) -> Bool {
  let byte_idx = index / 8
  let bit_idx = index % 8
  (self.bits[byte_idx] & (1 << bit_idx).to_byte()) != 0
}

///|
fn BloomFilter::add_hashes(
  self : BloomFilter,
  h1 : UInt64,
  h2 : UInt64,
) -> Unit {
  let m = self.bit_count.to_uint64()
  for i = 0; i < self.hash_count; i = i + 1 {
    let idx = ((h1 + i.to_uint64() * h2) % m).to_int()
    self.set_bit(idx)
  }
}

///|
fn BloomFilter::contains_hashes(
  self : BloomFilter,
  h1 : UInt64,
  h2 : UInt64,
) -> Bool {
  let m = self.bit_count.to_uint64()
  for i = 0; i < self.hash_count; i = i + 1 {
    let idx = ((h1 + i.to_uint64() * h2) % m).to_int()
    if !self.get_bit(idx) {
      return false
    }
  }
  true
}

///|
/// Inserts a byte sequence into the filter.
pub fn BloomFilter::add_bytes(self : BloomFilter, data : Bytes) -> Unit {
  let (h1, h2) = @hash.hash_pair(data)
  self.add_hashes(h1, h2)
}

///|
/// Inserts a UTF-8 string into the filter.
pub fn BloomFilter::add_string(self : BloomFilter, s : String) -> Unit {
  let (h1, h2) = @hash.hash_pair_string(s)
  self.add_hashes(h1, h2)
}

///|
/// Returns `true` if `data` may be in the set; `false` guarantees absence.
pub fn BloomFilter::contains_bytes(self : BloomFilter, data : Bytes) -> Bool {
  let (h1, h2) = @hash.hash_pair(data)
  self.contains_hashes(h1, h2)
}

///|
/// Returns `true` if `s` may be in the set; `false` guarantees absence.
pub fn BloomFilter::contains_string(self : BloomFilter, s : String) -> Bool {
  let (h1, h2) = @hash.hash_pair_string(s)
  self.contains_hashes(h1, h2)
}

///|
/// Number of addressable bits in the filter.
pub fn BloomFilter::bit_count(self : BloomFilter) -> Int32 {
  self.bit_count
}

///|
/// Number of hash probes performed per item.
pub fn BloomFilter::hash_count(self : BloomFilter) -> Int32 {
  self.hash_count
}

///|
/// Total number of set (1) bits in the underlying bitset.
pub fn BloomFilter::set_bits(self : BloomFilter) -> Int32 {
  let mut total = 0
  let len = self.bits.length()
  for i = 0; i < len; i = i + 1 {
    total += self.bits[i].popcnt()
  }
  total
}

///|
/// Approximate number of distinct elements inserted (`-(m/k) * ln(1 - X/m)`).
pub fn BloomFilter::estimated_count(self : BloomFilter) -> Double {
  let x = self.set_bits().to_double()
  let m = self.bit_count.to_double()
  if x == 0.0 {
    return 0.0
  }
  if x >= m {
    return @double.infinity
  }
  -(m / self.hash_count.to_double()) * @math.ln(1.0 - x / m)
}

///|
/// Current empirical false-positive probability estimated from fill ratio: `(X/m)^k`.
pub fn BloomFilter::estimated_fp_rate(self : BloomFilter) -> Double {
  let ratio = self.set_bits().to_double() / self.bit_count.to_double()
  @math.pow(ratio, self.hash_count.to_double())
}

///|
/// Clears all bits in the filter, preserving its capacity and hash count.
pub fn BloomFilter::clear(self : BloomFilter) -> Unit {
  let len = self.bits.length()
  for i = 0; i < len; i = i + 1 {
    self.bits[i] = 0
  }
}

///|
/// Raw byte-array byte size used by the bitset.
pub fn BloomFilter::memory_bytes(self : BloomFilter) -> Int32 {
  self.bits.length()
}
