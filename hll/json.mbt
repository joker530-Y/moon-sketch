///|
/// Export a JSON object containing the Base64-encoded binary snapshot.
pub fn HyperLogLog::to_json(self : HyperLogLog) -> Json {
  @hash.snapshot_json(self.to_bytes())
}

///|
/// Restore a JSON snapshot with the same validation as from_bytes.
pub fn HyperLogLog::from_json(value : Json) -> HyperLogLog raise HllError {
  guard @hash.snapshot_bytes(value) is Some(data) else {
    raise SerializationError(
      "expected a base64 snapshot string in the base64 field",
    )
  }
  HyperLogLog::from_bytes(data)
}
