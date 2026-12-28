///|
/// MTDG v1 (centroids) and v2 (exact integer frequencies), little endian: magic + version, compression, total, min, max
/// (four f64s), u32 count, then sorted (mean, weight) f64 pairs.
pub fn TDigest::to_bytes(self : TDigest) -> Bytes {
  self.compress()
  let buf = @buffer.Buffer()
  @hash.write_header(buf, "MTDG", if self.frequencies { 2 } else { 1 })
  @hash.write_f64_le(buf, self.compression)
  @hash.write_f64_le(buf, self.total)
  @hash.write_f64_le(buf, self.low)
  @hash.write_f64_le(buf, self.high)
  @hash.write_u32_le(buf, self.points.length().reinterpret_as_uint())
  for c in self.points {
    @hash.write_f64_le(buf, c.mean)
    @hash.write_f64_le(buf, c.weight)
  }
  buf.to_bytes()
}

///|
fn read_double(data : Bytes, offset : Int32) -> Double raise TDigestError {
  let x = @hash.read_f64_le(data, offset) catch {
    e => raise SerializationError(e.to_string())
  }
  if !x.is_finite() {
    raise SerializationError("non-finite field")
  }
  x
}

///|
/// Reject malformed lengths before allocating centroid storage.
pub fn TDigest::from_bytes(data : Bytes) -> TDigest raise TDigestError {
  let frequencies = data.length() >= 5 && data[4] == 2
  let off = @hash.check_header(data, "MTDG", if frequencies { 2 } else { 1 }) catch {
    e => raise SerializationError(e.to_string())
  }
  let compression = read_double(data, off)
  let total = read_double(data, off + 8)
  let low = read_double(data, off + 16)
  let high = read_double(data, off + 24)
  let count = @hash.read_u32_le(data, off + 32) catch {
    e => raise SerializationError(e.to_string())
  }
  let start = off + 36
  let len = data.length() - start
  if len % 16 != 0 || count != (len / 16).reinterpret_as_uint() {
    raise SerializationError("centroid count does not match length")
  }
  if compression < 10.0 ||
    low > high ||
    total < 0.0 ||
    (count == 0U) != (total == 0.0) ||
    (count == 0U && (low != 0.0 || high != 0.0)) {
    raise SerializationError("invalid digest metadata")
  }
  let points = []
  let mut previous = low
  let mut sum = 0.0
  for i in 0..<(len / 16) {
    let mean = read_double(data, start + i * 16)
    let weight = read_double(data, start + i * 16 + 8)
    if mean < previous || mean > high || weight <= 0.0 {
      raise SerializationError("invalid centroid")
    }
    if frequencies && (weight.trunc() != weight || (i > 0 && mean == previous)) {
      raise SerializationError("invalid frequency bin")
    }
    points.push({ mean, weight, })
    previous = mean
    sum += weight
  }
  // Insertion and compression sum the weights in different orders.
  if !sum.is_finite() || (sum - total).abs() > total * 1.0e-9 {
    raise SerializationError("inconsistent total weight")
  }
  if frequencies &&
    len > 0 &&
    (
      points[0].mean != low ||
      previous != high ||
      points.length().to_double() > compression ||
      total.trunc() != total
    ) {
    raise SerializationError("invalid frequency metadata")
  }
  { frequencies, compression, total, low, high, points, pending: 0, }
}
