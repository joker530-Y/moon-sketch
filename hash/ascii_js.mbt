// Reuse the initial FNV states for HLL and common CMS rows.
// Arbitrary seeds follow the same computation.

///|
#cfg(target="js")
fn limbs(seed : UInt64) -> (UInt32, UInt32) {
  let h = FNV_OFFSET_BASIS ^ splitmix64(seed)
  (h.to_uint(), (h >> 32).to_uint())
}

///|
#cfg(target="js")
let hll_start : (UInt32, UInt32) = limbs(0x6a09e667f3bcc908UL)

///|
#cfg(target="js")
let row_starts : FixedArray[(UInt32, UInt32)] = FixedArray::makei(8, i => {
  limbs(0x243f6a8885a308d3UL + i.to_uint64())
})

///|
#cfg(target="js")
pub fn hash_string(s : String, seed~ : UInt64 = 0UL) -> UInt64 {
  let (lo, hi) = hash_string_words(s, seed~)
  (hi.to_uint64() << 32) | lo.to_uint64()
}

///|
/// Low and high 32-bit words of hash_string, in that order.
#cfg(target="js")
pub fn hash_string_words(s : String, seed~ : UInt64 = 0UL) -> (UInt32, UInt32) {
  let row = seed - 0x243f6a8885a308d3UL
  let h = if seed == 0x6a09e667f3bcc908UL {
    hll_start
  } else if row < 8UL {
    row_starts[row.to_int()]
  } else {
    limbs(seed)
  }
  let mut lo = h.0
  let mut hi = h.1
  // FNV prime = 2^40 + 435. Split the low limb at bit 16
  // to recover the carry without a floating point conversion.
  for i in 0..<s.length() {
    let u = s[i].to_int()
    if u >= 128 {
      let full = hash_bytes(@utf8.encode(s), seed~)
      return (full.to_uint(), (full >> 32).to_uint())
    }
    lo = lo ^ u.reinterpret_as_uint()
    let carry = ((lo >> 16) * 435U + (((lo & 65535U) * 435U) >> 16)) >> 16
    hi = hi * 435U + (lo << 8) + carry
    lo = lo * 435U
  }
  finish(lo ^ s.length().reinterpret_as_uint(), hi)
}

///|
// Upper limb of the unsigned product. Each intermediate fits in 32 bits.
#cfg(target="js")
fn product_high(x : UInt32, y : UInt32) -> UInt32 {
  let a = x >> 16
  let b = x & 65535U
  let c = y >> 16
  let d = y & 65535U
  let cross = a * d + ((b * d) >> 16)
  a * c + (cross >> 16) + (((cross & 65535U) + b * c) >> 16)
}

///|
// Same SplitMix64 permutation as the byte path, keeping both words.
#cfg(target="js")
fn finish(low : UInt32, high : UInt32) -> (UInt32, UInt32) {
  let mut lo = low + 0x7f4a7c15U
  let mut hi = high + 0x9e3779b9U + (if lo < low { 1U } else { 0U })
  lo = lo ^ (lo >> 30) ^ (hi << 2)
  hi = hi ^ (hi >> 30)
  hi = hi * 0x1ce4e5b9U + lo * 0xbf58476dU + product_high(lo, 0x1ce4e5b9U)
  lo = lo * 0x1ce4e5b9U
  lo = lo ^ (lo >> 27) ^ (hi << 5)
  hi = hi ^ (hi >> 27)
  hi = hi * 0x133111ebU + lo * 0x94d049bbU + product_high(lo, 0x133111ebU)
  lo = lo * 0x133111ebU
  lo = lo ^ (lo >> 31) ^ (hi << 1)
  hi = hi ^ (hi >> 31)
  (lo, hi)
}
