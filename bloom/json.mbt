///|
/// Export a JSON object containing the Base64-encoded binary snapshot.
pub fn BloomFilter::to_json(self : BloomFilter) -> Json {
  @hash.snapshot_json(self.to_bytes())
}

///|
/// Restore a JSON snapshot with the same validation as from_bytes.
pub fn BloomFilter::from_json(value : Json) -> BloomFilter raise BloomError {
  guard @hash.snapshot_bytes(value) is Some(data) else {
    raise SerializationError(
      "expected a base64 snapshot string in the base64 field",
    )
  }
  BloomFilter::from_bytes(data)
}
