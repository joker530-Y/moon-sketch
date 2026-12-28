///|
/// Export a JSON object containing the Base64-encoded binary snapshot.
pub fn TDigest::to_json(self : TDigest) -> Json {
  @hash.snapshot_json(self.to_bytes())
}

///|
/// Restore a JSON snapshot with the same validation as from_bytes.
pub fn TDigest::from_json(
  value : Json,
  p221_gaps~ : Bool = false,
) -> TDigest raise TDigestError {
  guard @hash.snapshot_bytes(value) is Some(data) else {
    raise SerializationError(
      "expected a base64 snapshot string in the base64 field",
    )
  }
  TDigest::from_bytes(data, p221_gaps~)
}
