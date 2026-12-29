// Reuse the initial FNV states for HLL and common CMS rows.
// Arbitrary seeds follow the same computation.
///|
#cfg(target="js")
let hll_start : UInt64 = FNV_OFFSET_BASIS ^ splitmix64(0x6a09e667f3bcc908UL)

///|
#cfg(target="js")
let row_starts : FixedArray[UInt64] = FixedArray::makei(8, i => {
  FNV_OFFSET_BASIS ^ splitmix64(0x243f6a8885a308d3UL + i.to_uint64())
})

///|
#cfg(target="js")
pub fn hash_string(s : String, seed~ : UInt64 = 0UL) -> UInt64 {
  let row = seed - 0x243f6a8885a308d3UL
  let h = if seed == 0x6a09e667f3bcc908UL {
    hll_start
  } else if row < 8UL {
    row_starts[row.to_int()]
  } else {
    FNV_OFFSET_BASIS ^ splitmix64(seed)
  }
  let mut lo = h.to_uint()
  let mut hi = (h >> 32).to_uint()
  // FNV prime = 2^40 + 435. The low limb product fits in 41 bits,
  // exactly representable as a JS Number, including its carry.
  for i in 0..<s.length() {
    let u = s[i].to_int()
    if u >= 128 {
      return hash_bytes(@utf8.encode(s), seed~)
    }
    lo = lo ^ u.reinterpret_as_uint()
    let carry = (lo.to_double() * (435.0 / 4294967296.0)).to_uint()
    hi = hi * 435U + (lo << 8) + carry
    lo = lo * 435U
  }
  splitmix64(
    (hi.to_uint64() << 32) | (lo ^ s.length().reinterpret_as_uint()).to_uint64(),
  )
}
