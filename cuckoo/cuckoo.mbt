///|
const BUCKET_SIZE : Int32 = 4

///|
const MAX_KICKS : Int32 = 500

///|
/// Errors raised by `CuckooFilter` operations.
#derive(Eq, Debug)
pub suberror CuckooError {
  InvalidParameter(String)
  SerializationError(String)
}

///|
/// Space-efficient probabilistic set supporting insertion, lookup, and deletion.
/// Uses power-of-two buckets with 4 slots per bucket and non-zero 16-bit fingerprints.
struct CuckooFilter {
  num_buckets : Int32
  buckets : FixedArray[UInt16]
  mut count : Int32
  mut rng_state : UInt64
}

///|
fn next_pow2(n : Int32) -> Int32 {
  let mut p = 1
  while p < n && p < 0x40000000 {
    p = p << 1
  }
  p
}

///|
fn fingerprint_and_index(data : Bytes, num_buckets : Int32) -> (UInt16, Int32) {
  let h = @hash.hash_bytes(data, seed=0x9e3779b97f4a7c15UL)
  let raw_fp = ((h >> 32) & 0xffffUL).to_uint16()
  let fp : UInt16 = if raw_fp == (0 : UInt16) { (1 : UInt16) } else { raw_fp }
  let mask = (num_buckets - 1).to_uint64()
  let i1 = (h & mask).to_int()
  (fp, i1)
}

///|
fn alt_index(index : Int32, fp : UInt16, num_buckets : Int32) -> Int32 {
  let h = @hash.hash_u64(fp.to_uint64(), seed=0x5bd1e995UL)
  let mask = (num_buckets - 1).to_uint64()
  ((index.to_uint64() ^ h) & mask).to_int()
}

///|
/// Creates a `CuckooFilter` sized to hold at least `capacity` items
/// (rounded up to a power-of-two number of 4-slot buckets).
pub fn CuckooFilter::new(capacity : Int32) -> CuckooFilter raise CuckooError {
  if capacity <= 0 {
    raise InvalidParameter("capacity must be > 0")
  }
  // Check the rounded slot count against the 13-byte header and u16 payload.
  let needed_buckets = 1 + (capacity - 1) / BUCKET_SIZE
  let num_buckets = next_pow2(
    if needed_buckets < 2 {
      2
    } else {
      needed_buckets
    },
  )
  if num_buckets > (2147483647 - 13) / 2 / BUCKET_SIZE {
    raise InvalidParameter("rounded capacity exceeds snapshot size")
  }
  {
    num_buckets,
    buckets: FixedArray::make(num_buckets * BUCKET_SIZE, (0 : UInt16)),
    count: 0,
    rng_state: 0x243f6a8885a308d3UL,
  }
}

///|
fn CuckooFilter::next_rand_slot(self : CuckooFilter) -> Int32 {
  self.rng_state = @hash.splitmix64(self.rng_state)
  (self.rng_state & 3UL).to_int()
}

///|
fn CuckooFilter::next_rand_bit(self : CuckooFilter) -> Bool {
  self.rng_state = @hash.splitmix64(self.rng_state)
  (self.rng_state & 1UL) == 1UL
}

///|
fn CuckooFilter::try_insert_bucket(
  self : CuckooFilter,
  bucket_idx : Int32,
  fp : UInt16,
) -> Bool {
  let base = bucket_idx * BUCKET_SIZE
  for s = 0; s < BUCKET_SIZE; s = s + 1 {
    if self.buckets[base + s] == (0 : UInt16) {
      self.buckets[base + s] = fp
      self.count += 1
      return true
    }
  }
  false
}

///|
fn CuckooFilter::bucket_contains(
  self : CuckooFilter,
  bucket_idx : Int32,
  fp : UInt16,
) -> Bool {
  let base = bucket_idx * BUCKET_SIZE
  for s = 0; s < BUCKET_SIZE; s = s + 1 {
    if self.buckets[base + s] == fp {
      return true
    }
  }
  false
}

///|
/// Inserts a byte sequence. Returns `false` if the table is too full to relocate.
pub fn CuckooFilter::insert_bytes(self : CuckooFilter, data : Bytes) -> Bool {
  let (fp, i1) = fingerprint_and_index(data, self.num_buckets)
  let i2 = alt_index(i1, fp, self.num_buckets)
  if self.try_insert_bucket(i1, fp) || self.try_insert_bucket(i2, fp) {
    return true
  }
  let mut idx = if self.next_rand_bit() { i1 } else { i2 }
  let mut cur_fp = fp
  let history : Array[(Int32, UInt16)] = []
  for _n = 0; _n < MAX_KICKS; _n = _n + 1 {
    let slot = self.next_rand_slot()
    let pos = idx * BUCKET_SIZE + slot
    let evicted = self.buckets[pos]
    history.push((pos, evicted))
    self.buckets[pos] = cur_fp
    cur_fp = evicted
    idx = alt_index(idx, cur_fp, self.num_buckets)
    if self.try_insert_bucket(idx, cur_fp) {
      return true
    }
  }
  // Roll back relocations so previously inserted fingerprints are never lost.
  for j = history.length() - 1; j >= 0; j = j - 1 {
    let (pos, prev_fp) = history[j]
    self.buckets[pos] = prev_fp
  }
  false
}

///|
/// Inserts a UTF-8 string. Returns `false` if the table is too full.
pub fn CuckooFilter::insert_string(self : CuckooFilter, s : String) -> Bool {
  self.insert_bytes(@hash.encode_string(s))
}

///|
/// Returns `true` if `data` may be in the filter; `false` guarantees absence.
pub fn CuckooFilter::contains_bytes(self : CuckooFilter, data : Bytes) -> Bool {
  let (fp, i1) = fingerprint_and_index(data, self.num_buckets)
  if self.bucket_contains(i1, fp) {
    return true
  }
  let i2 = alt_index(i1, fp, self.num_buckets)
  self.bucket_contains(i2, fp)
}

///|
/// Returns `true` if `s` may be in the filter; `false` guarantees absence.
pub fn CuckooFilter::contains_string(self : CuckooFilter, s : String) -> Bool {
  self.contains_bytes(@hash.encode_string(s))
}

///|
/// Number of fingerprints currently stored.
pub fn CuckooFilter::len(self : CuckooFilter) -> Int32 {
  self.count
}

///|
/// Total slot capacity (`num_buckets * 4`).
pub fn CuckooFilter::capacity(self : CuckooFilter) -> Int32 {
  self.num_buckets * BUCKET_SIZE
}

///|
/// Current fraction of occupied slots (`len / capacity`).
pub fn CuckooFilter::load_factor(self : CuckooFilter) -> Double {
  self.count.to_double() / self.capacity().to_double()
}

///|
/// Raw array byte size used by the bucket table.
pub fn CuckooFilter::memory_bytes(self : CuckooFilter) -> Int32 {
  self.buckets.length() * 2
}
