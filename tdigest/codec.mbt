///|
/// MTDG: magic, version, four little-endian f64s (compression, total,
/// min, max), u32 count, then sorted (mean, weight) f64 pairs.
/// v2 appends a histogram mode byte and one point-mass flag per pair.
/// v3 uses the tagged layout with gap-aware compressed interpolation.
/// v4 keeps that layout but discounts a dominant jump in the gap scale.
/// Unmodified legacy snapshots retain their original encoding.
pub fn TDigest::to_bytes(self : TDigest) -> Bytes {
  self.compress()
  let buf = @buffer.Buffer()
  let version = if self.wire >= 3 && self.frequencies { 2 } else { self.wire }
  let tagged = version >= 2
  @hash.write_header(buf, "MTDG", version)
  @hash.write_f64_le(buf, self.compression)
  @hash.write_f64_le(buf, self.total)
  @hash.write_f64_le(buf, self.low)
  @hash.write_f64_le(buf, self.high)
  @hash.write_u32_le(buf, self.points.length().reinterpret_as_uint())
  for c in self.points {
    @hash.write_f64_le(buf, c.mean)
    @hash.write_f64_le(buf, c.weight())
  }
  if tagged {
    buf.write_byte(if self.frequencies { 1 } else { 0 })
    for c in self.points {
      buf.write_byte(if c.atom() { 1 } else { 0 })
    }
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
/// Set p221_gaps only for snapshots known to use P2.2.1 interpolation.
pub fn TDigest::from_bytes(
  data : Bytes,
  p221_gaps~ : Bool = false,
) -> TDigest raise TDigestError {
  let wire = if data.length() >= 5 && data[4] >= 2 && data[4] <= 4 {
    data[4].to_int()
  } else {
    1
  }
  let tagged = wire >= 2
  let off = @hash.check_header(data, "MTDG", wire) catch {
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
  let stride = if tagged { 17 } else { 16 }
  let payload = if tagged { len - 1 } else { len }
  let n = payload / stride
  if payload < 0 || payload % stride != 0 || count != n.reinterpret_as_uint() {
    raise SerializationError("centroid count does not match length")
  }
  let flags = start + 16 * n
  if tagged && data[flags] > 1 {
    raise SerializationError("invalid histogram flag")
  }
  let frequencies = tagged && data[flags] == 1
  if (wire >= 3 && frequencies) ||
    compression < 10.0 ||
    low > high ||
    total < 0.0 ||
    (count == 0U) != (total == 0.0) ||
    (count == 0U && (low != 0.0 || high != 0.0)) {
    raise SerializationError("invalid digest metadata")
  }
  let points = []
  let mut previous = low
  // Keep the ordinary and subnormal paths unchanged. Near Double.MAX,
  // a different summation order can round a finite total to infinity.
  // Halving both sides leaves headroom without changing the wire values.
  let scale = if total > 8.988465674311578e307 { 0.5 } else { 1.0 }
  let expected = total * scale
  let mut sum = 0.0
  for i in 0..<n {
    let mean = read_double(data, start + i * 16)
    let weight = read_double(data, start + i * 16 + 8)
    if mean < previous || mean > high || weight <= 0.0 {
      raise SerializationError("invalid centroid")
    }
    if frequencies && (weight.trunc() != weight || (i > 0 && mean == previous)) {
      raise SerializationError("invalid frequency bin")
    }
    let flag : Byte = if tagged { data[flags + 1 + i] } else { 0 }
    let atom = flag == 1
    if flag > 1 ||
      (atom && (weight < 2.0 || weight.trunc() != weight)) ||
      (frequencies && atom != (weight >= 2.0)) {
      raise SerializationError("invalid point mass flag")
    }
    points.push(centroid(mean, weight, atom))
    previous = mean
    sum += weight * scale
  }
  // Insertion and compression sum the weights in different orders.
  if !sum.is_finite() || (sum - expected).abs() > expected * 1.0e-9 {
    raise SerializationError("inconsistent total weight")
  }
  if frequencies &&
    n > 0 &&
    (
      points[0].mean != low ||
      previous != high ||
      points.length().to_double() > compression ||
      total.trunc() != total
    ) {
    raise SerializationError("invalid frequency metadata")
  }
  let digest : TDigest = {
    span: 0.0,
    wire,
    p221_gaps,
    frequencies,
    compression,
    total,
    low,
    high,
    points,
    counts: None,
    masses: None,
    reads: 0,
    pending: 0,
  }
  digest.span = digest.gap_threshold()
  digest
}
