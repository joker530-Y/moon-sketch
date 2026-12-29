///|
const FNV_OFFSET_BASIS : UInt64 = 0xcbf29ce484222325UL

///|
const FNV_PRIME : UInt64 = 0x100000001b3UL

///|
/// Computes the standard 64-bit FNV-1a hash of a byte sequence.
pub fn fnv1a64(data : Bytes) -> UInt64 {
  let mut h = FNV_OFFSET_BASIS
  let len = data.length()
  for i = 0; i < len; i = i + 1 {
    h = h ^ data[i].to_uint64()
    h = h * FNV_PRIME
  }
  h
}

///|
/// Applies the SplitMix64 finalizer / mixing function to a 64-bit integer.
/// Produces strong avalanche behavior with full 64-bit output entropy.
pub fn splitmix64(x : UInt64) -> UInt64 {
  let mut z = x + 0x9e3779b97f4a7c15UL
  z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9UL
  z = (z ^ (z >> 27)) * 0x94d049bb133111ebUL
  z ^ (z >> 31)
}

///|
/// Deterministic seeded 64-bit hash for arbitrary bytes.
/// Uses FNV-1a absorption (mixed with length and seed) followed by SplitMix64 finalization.
pub fn hash_bytes(data : Bytes, seed~ : UInt64 = 0UL) -> UInt64 {
  let mut h = FNV_OFFSET_BASIS ^ splitmix64(seed)
  let len = data.length()
  for i = 0; i < len; i = i + 1 {
    h = h ^ data[i].to_uint64()
    h = h * FNV_PRIME
  }
  splitmix64(h ^ len.to_uint64())
}

///|
/// Deterministic seeded 64-bit hash for UTF-8 encoded strings.
#cfg(not(target="js"))
pub fn hash_string(s : String, seed~ : UInt64 = 0UL) -> UInt64 {
  // ASCII code units already have their UTF-8 byte values. Fall back to
  // the canonical encoder for non-ASCII, including surrogate pairs.
  let mut h = FNV_OFFSET_BASIS ^ splitmix64(seed)
  for i in 0..<s.length() {
    let u = s[i]
    if u.to_int() >= 128 {
      return hash_bytes(@utf8.encode(s), seed~)
    }
    h = (h ^ u.to_uint64()) * FNV_PRIME
  }
  splitmix64(h ^ s.length().to_uint64())
}

///|
/// Deterministic seeded 64-bit hash for a single 64-bit unsigned integer.
pub fn hash_u64(value : UInt64, seed~ : UInt64 = 0UL) -> UInt64 {
  splitmix64(value ^ splitmix64(seed + 0x517cc1b727220a95UL))
}

///|
/// Returns two independent 64-bit hashes `(h1, h2)` suitable for
/// Kirsch-Mitzenmacher double hashing (`h_i = h1 + i * h2`).
/// `h2` is forced to be odd so it is coprime with any power-of-two table size.
pub fn hash_pair(data : Bytes) -> (UInt64, UInt64) {
  let h1 = hash_bytes(data, seed=0x243f6a8885a308d3UL)
  let h2 = hash_bytes(data, seed=0x13198a2e03707344UL) | 1UL
  (h1, h2)
}

///|
/// Returns two independent 64-bit hashes `(h1, h2)` for a UTF-8 string.
pub fn hash_pair_string(s : String) -> (UInt64, UInt64) {
  (
    hash_string(s, seed=0x243f6a8885a308d3UL),
    hash_string(s, seed=0x13198a2e03707344UL) | 1UL,
  )
}

///|
/// Encodes a string into UTF-8 bytes.
pub fn encode_string(s : String) -> Bytes {
  @utf8.encode(s)
}

///|
/// Low and high 32-bit words of hash_string, in that order.
#cfg(not(target="js"))
pub fn hash_string_words(s : String, seed~ : UInt64 = 0UL) -> (UInt32, UInt32) {
  let full = hash_string(s, seed~)
  (full.to_uint(), (full >> 32).to_uint())
}
