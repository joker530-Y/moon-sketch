///|
/// Errors raised by `HyperLogLog` operations.
#derive(Eq, Debug)
pub suberror HllError {
  InvalidPrecision(Int32)
  PrecisionMismatch(expected~ : Int32, actual~ : Int32)
  SerializationError(String)
}

///|
/// HyperLogLog cardinality estimator using `2^precision` 8-bit registers
/// with small-range Linear Counting bias correction.
struct HyperLogLog {
  precision : Int32
  num_registers : Int32
  registers : FixedArray[Byte]
}

///|
fn alpha_m(m : Int32) -> Double {
  match m {
    16 => 0.673
    32 => 0.697
    64 => 0.709
    _ => {
      let mf = m.to_double()
      0.7213 / (1.0 + 1.079 / mf)
    }
  }
}

///|
/// Creates a `HyperLogLog` estimator with precision `p` in `[4, 16]`.
/// Higher `p` lowers relative error (`~1.04 / sqrt(2^p)`) at `2^p` bytes of memory.
pub fn HyperLogLog::new(precision : Int32) -> HyperLogLog raise HllError {
  if precision < 4 || precision > 16 {
    raise InvalidPrecision(precision)
  }
  let num_registers = 1 << precision
  {
    precision,
    num_registers,
    registers: FixedArray::make(num_registers, b'\x00'),
  }
}

///|
fn HyperLogLog::add_hash(self : HyperLogLog, h : UInt64) -> Unit {
  let idx = (h >> (64 - self.precision)).to_int()
  let rem = h << self.precision
  let remaining_bits = 64 - self.precision
  let rho = if rem == 0UL {
    remaining_bits + 1
  } else {
    let lead = rem.clz()
    if lead >= remaining_bits {
      remaining_bits + 1
    } else {
      lead + 1
    }
  }
  let cur = self.registers[idx].to_int()
  if rho > cur {
    self.registers[idx] = rho.to_byte()
  }
}

///|
/// Inserts a byte sequence into the estimator.
pub fn HyperLogLog::add_bytes(self : HyperLogLog, data : Bytes) -> Unit {
  self.add_hash(@hash.hash_bytes(data, seed=0x6a09e667f3bcc908UL))
}

///|
/// Inserts a UTF-8 string into the estimator.
pub fn HyperLogLog::add_string(self : HyperLogLog, s : String) -> Unit {
  let (lo, hi) = @hash.hash_string_words(s, seed=0x6a09e667f3bcc908UL)
  let idx = (hi >> (32 - self.precision)).reinterpret_as_int()
  let rest = hi << self.precision
  let rank = if rest == 0U {
    33 - self.precision + lo.clz()
  } else {
    rest.clz() + 1
  }
  if rank > self.registers[idx].to_int() {
    self.registers[idx] = rank.to_byte()
  }
}

///|
/// Inserts a 64-bit unsigned integer into the estimator.
pub fn HyperLogLog::add_u64(self : HyperLogLog, value : UInt64) -> Unit {
  self.add_hash(@hash.hash_u64(value, seed=0x6a09e667f3bcc908UL))
}

///|
/// Estimates the number of distinct elements inserted so far.
pub fn HyperLogLog::count(self : HyperLogLog) -> Double {
  let m = self.num_registers
  let mf = m.to_double()
  let mut inv_sum = 0.0
  let mut zeros = 0
  for i = 0; i < m; i = i + 1 {
    let r = self.registers[i].to_int()
    if r == 0 {
      zeros += 1
      inv_sum += 1.0
    } else {
      inv_sum += 1.0 / (1UL << r).to_double()
    }
  }
  let raw = alpha_m(m) * mf * mf / inv_sum
  if raw <= 2.5 * mf && zeros > 0 {
    // Small-range correction via Linear Counting.
    mf * @math.ln(mf / zeros.to_double())
  } else {
    raw
  }
}

///|
/// Precision parameter `p` (registers = `2^p`).
pub fn HyperLogLog::precision(self : HyperLogLog) -> Int32 {
  self.precision
}

///|
/// Total number of registers (`2^p`).
pub fn HyperLogLog::register_count(self : HyperLogLog) -> Int32 {
  self.num_registers
}

///|
/// Theoretical standard relative error (`1.04 / sqrt(m)`).
pub fn HyperLogLog::relative_error(self : HyperLogLog) -> Double {
  1.04 / @math.pow(self.num_registers.to_double(), 0.5)
}

///|
/// Resets all registers to zero.
pub fn HyperLogLog::clear(self : HyperLogLog) -> Unit {
  let m = self.num_registers
  for i = 0; i < m; i = i + 1 {
    self.registers[i] = b'\x00'
  }
}

///|
/// Raw register-array byte size (`2^p` bytes).
pub fn HyperLogLog::memory_bytes(self : HyperLogLog) -> Int32 {
  self.registers.length()
}
