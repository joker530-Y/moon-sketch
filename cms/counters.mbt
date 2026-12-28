// Storage only: neither logical dimensions nor the v1/v2 wire format change.
// Packed cells use two bytes. A sentinel redirects large counts to the map.

///|
priv enum Counters {
  Full(FixedArray[UInt64])
  Packed(FixedArray[Byte], Map[Int32, UInt64])
}

///|
fn Counters::new(n : Int32, compact : Bool) -> Counters {
  if compact {
    Packed(FixedArray::make(n * 2, 0), {})
  } else {
    Full(FixedArray::make(n, 0UL))
  }
}

///|
fn Counters::get(self : Counters, i : Int32) -> UInt64 {
  match self {
    Full(a) => a[i]
    Packed(a, large) => {
      let v = a[i * 2].to_int() | (a[i * 2 + 1].to_int() << 8)
      if v == 65535 {
        large[i]
      } else {
        v.to_uint64()
      }
    }
  }
}

// Only used for monotone writes. clear() resets both stores together.

///|
fn Counters::put(self : Counters, i : Int32, v : UInt64) -> Unit {
  match self {
    Full(a) => a[i] = v
    Packed(a, large) =>
      if v >= 65535UL {
        large[i] = v
        a[2 * i] = 255
        a[2 * i + 1] = 255
      } else {
        a[2 * i] = v.to_byte()
        a[2 * i + 1] = (v >> 8).to_byte()
      }
  }
}

///|
fn Counters::copy(self : Counters) -> Counters {
  match self {
    Full(a) => Full(a.copy())
    Packed(a, large) => Packed(a.copy(), large.copy())
  }
}

///|
fn Counters::clear(self : Counters) -> Unit {
  match self {
    Full(a) => a.fill(0UL)
    Packed(a, large) => {
      a.fill(0)
      large.clear()
    }
  }
}

///|
fn packed_payload(bytes : Int32, spills : Int32) -> Int64 {
  bytes.to_int64() + spills.to_int64() * 12L
}

///|
fn payload_int32(n : Int64) -> Int32 {
  if n > 2147483647L {
    2147483647
  } else {
    n.to_int()
  }
}

///|
fn Counters::payload(self : Counters) -> Int64 {
  match self {
    Full(a) => a.length().to_int64() * 8L
    Packed(a, large) => packed_payload(a.length(), large.length())
  }
}
