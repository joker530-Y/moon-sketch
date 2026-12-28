///|
/// Export a JSON object containing the Base64-encoded binary snapshot.
pub fn CuckooFilter::to_json(self : CuckooFilter) -> Json {
  @hash.snapshot_json(self.to_bytes())
}

///|
/// Restore a JSON snapshot with the same validation as from_bytes.
pub fn CuckooFilter::from_json(value : Json) -> CuckooFilter raise CuckooError {
  guard @hash.snapshot_bytes(value) is Some(data) else {
    raise SerializationError(
      "expected a base64 snapshot string in the base64 field",
    )
  }
  CuckooFilter::from_bytes(data)
}
