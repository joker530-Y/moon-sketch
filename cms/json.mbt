///|
/// Export a JSON object containing the Base64-encoded binary snapshot.
pub fn CountMinSketch::to_json(self : CountMinSketch) -> Json {
  @hash.snapshot_json(self.to_bytes())
}

///|
/// Restore a JSON snapshot with the same validation as from_bytes.
pub fn CountMinSketch::from_json(
  value : Json,
  compact~ : Bool = false,
) -> CountMinSketch raise CmsError {
  guard @hash.snapshot_bytes(value) is Some(data) else {
    raise SerializationError(
      "expected a base64 snapshot string in the base64 field",
    )
  }
  CountMinSketch::from_bytes(data, compact~)
}
