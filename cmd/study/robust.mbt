///|
#export_name("weighted")
pub fn weighted(d : @tdigest.TDigest, x : Double, w : Double) -> Unit {
  d.add(x, weight=w) catch {
    _ => abort("add")
  }
}

///|
#export_name("snapshot")
pub fn snapshot(d : @tdigest.TDigest) -> String {
  d.to_json().stringify()
}

///|
#export_name("restore")
pub fn restore(data : String) -> @tdigest.TDigest {
  @tdigest.TDigest::from_json(@json.parse(data)) catch {
    _ => abort("restore")
  }
}
