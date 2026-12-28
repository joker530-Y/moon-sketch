///|
const HLL_MAGIC : String = "MHLL"

///|
const HLL_VERSION : Int32 = 1

///|
/// Merges `other` into `self` by taking element-wise maximum across registers.
/// Both estimators must use identical `precision`.
pub fn HyperLogLog::merge(
  self : HyperLogLog,
  other : HyperLogLog,
) -> Unit raise HllError {
  if self.precision != other.precision {
    raise PrecisionMismatch(expected=self.precision, actual=other.precision)
  }
  let m = self.num_registers
  for i = 0; i < m; i = i + 1 {
    if other.registers[i] > self.registers[i] {
      self.registers[i] = other.registers[i]
    }
  }
}

///|
/// Serializes the estimator into a compact binary snapshot.
/// Format: 4-byte magic (`MHLL`) | 1-byte version | 1-byte precision | registers[2^p bytes].
pub fn HyperLogLog::to_bytes(self : HyperLogLog) -> Bytes {
  let m = self.num_registers
  let buf = @buffer.Buffer(capacity=6 + m)
  @hash.write_header(buf, HLL_MAGIC, HLL_VERSION)
  buf.write_byte(self.precision.to_byte())
  for i = 0; i < m; i = i + 1 {
    buf.write_byte(self.registers[i])
  }
  buf.to_bytes()
}

///|
/// Restores a `HyperLogLog` from a binary snapshot produced by `to_bytes`.
pub fn HyperLogLog::from_bytes(data : Bytes) -> HyperLogLog raise HllError {
  let off = @hash.check_header(data, HLL_MAGIC, HLL_VERSION) catch {
    e => raise SerializationError(e.to_string())
  }
  if off >= data.length() {
    raise SerializationError("missing precision byte")
  }
  let precision = data[off].to_int()
  if precision < 4 || precision > 16 {
    raise SerializationError("invalid precision in snapshot header")
  }
  let num_registers = 1 << precision
  let data_off = off + 1
  if data_off + num_registers != data.length() {
    raise SerializationError("snapshot byte length mismatch")
  }
  let registers = FixedArray::make(num_registers, b'\x00')
  for i = 0; i < num_registers; i = i + 1 {
    if data[data_off + i].to_int() > 65 - precision {
      raise SerializationError("register exceeds maximum rank")
    }
    registers[i] = data[data_off + i]
  }
  { precision, num_registers, registers, }
}
