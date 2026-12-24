///|
/// Errors returned while decoding binary sketch snapshots.
#derive(Eq, Debug)
pub suberror CodecError {
  UnexpectedEof(offset~ : Int32, needed~ : Int32, total~ : Int32)
  InvalidHeader(expected~ : String)
  UnsupportedVersion(found~ : Int32, supported~ : Int32)
}

///|
/// Formats a `CodecError` into a human-readable message.
pub fn CodecError::to_string(self : CodecError) -> String {
  match self {
    UnexpectedEof(offset~, needed~, total~) =>
      "unexpected EOF at offset " +
      offset.to_string() +
      " (needed " +
      needed.to_string() +
      ", total " +
      total.to_string() +
      ")"
    InvalidHeader(expected~) => "invalid header magic, expected " + expected
    UnsupportedVersion(found~, supported~) =>
      "unsupported version " +
      found.to_string() +
      " (supported " +
      supported.to_string() +
      ")"
  }
}

///|
/// Appends a 32-bit unsigned integer in little-endian byte order.
pub fn write_u32_le(buf : @buffer.Buffer, value : UInt32) -> Unit {
  buf.write_byte((value & 0xffU).to_byte())
  buf.write_byte(((value >> 8) & 0xffU).to_byte())
  buf.write_byte(((value >> 16) & 0xffU).to_byte())
  buf.write_byte(((value >> 24) & 0xffU).to_byte())
}

///|
/// Reads a 32-bit unsigned integer in little-endian byte order from `offset`.
pub fn read_u32_le(data : Bytes, offset : Int32) -> UInt32 raise CodecError {
  let total = data.length()
  if offset < 0 || offset + 4 > total {
    raise UnexpectedEof(offset~, needed=4, total~)
  }
  data[offset].to_uint() |
  (data[offset + 1].to_uint() << 8) |
  (data[offset + 2].to_uint() << 16) |
  (data[offset + 3].to_uint() << 24)
}

///|
/// Appends a 64-bit unsigned integer in little-endian byte order.
pub fn write_u64_le(buf : @buffer.Buffer, value : UInt64) -> Unit {
  for i = 0; i < 8; i = i + 1 {
    buf.write_byte(((value >> (i * 8)) & 0xffUL).to_byte())
  }
}

///|
/// Reads a 64-bit unsigned integer in little-endian byte order from `offset`.
pub fn read_u64_le(data : Bytes, offset : Int32) -> UInt64 raise CodecError {
  let total = data.length()
  if offset < 0 || offset + 8 > total {
    raise UnexpectedEof(offset~, needed=8, total~)
  }
  let mut out = 0UL
  for i = 0; i < 8; i = i + 1 {
    out = out | (data[offset + i].to_uint64() << (i * 8))
  }
  out
}

///|
/// Appends an IEEE-754 64-bit floating-point number in little-endian byte order.
pub fn write_f64_le(buf : @buffer.Buffer, value : Double) -> Unit {
  write_u64_le(buf, value.reinterpret_as_uint64())
}

///|
/// Reads an IEEE-754 64-bit floating-point number in little-endian byte order.
pub fn read_f64_le(data : Bytes, offset : Int32) -> Double raise CodecError {
  read_u64_le(data, offset).reinterpret_as_double()
}

///|
/// Appends a 4-byte ASCII magic header followed by a 1-byte format version.
pub fn write_header(
  buf : @buffer.Buffer,
  magic : String,
  version : Int32,
) -> Unit {
  let m = @utf8.encode(magic)
  let len = m.length()
  for i = 0; i < len; i = i + 1 {
    buf.write_byte(m[i])
  }
  buf.write_byte((version & 0xff).to_byte())
}

///|
/// Verifies a 4-byte ASCII magic header and 1-byte version at offset 0.
/// Returns the byte offset immediately after the header.
pub fn check_header(
  data : Bytes,
  magic : String,
  supported_version : Int32,
) -> Int32 raise CodecError {
  let m = @utf8.encode(magic)
  let header_len = m.length() + 1
  let total = data.length()
  if total < header_len {
    raise UnexpectedEof(offset=0, needed=header_len, total~)
  }
  for i = 0; i < m.length(); i = i + 1 {
    if data[i] != m[i] {
      raise InvalidHeader(expected=magic)
    }
  }
  let found = data[m.length()].to_int()
  if found != supported_version {
    raise UnsupportedVersion(found~, supported=supported_version)
  }
  header_len
}
