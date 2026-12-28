///|
/// JSON carries the binary header and payload together to preserve UInt64
/// counters and floating point values across language boundaries.
pub fn snapshot_json(data : Bytes) -> Json {
  { "base64": @base64.encode(data[:], padding=true) }
}

///|
/// Decode only the envelope. The caller must validate the binary snapshot.
pub fn snapshot_bytes(value : Json) -> Bytes? {
  match value {
    { "base64": String(text), .. } => {
      let data = @base64.decode(text[:], ignore_whitespace=false) catch {
        _ => return None
      }
      Some(data)
    }
    _ => None
  }
}
