///|
// The rank of every sample is known before permutation. Replacing the
// largest value cannot change the two order statistics bracketing P90.
fn trial(n : Int32, stride : Int32, mode : String) -> Unit raise {
  let d = @tdigest.TDigest::new()
  let doubled = mode == "weighted" || mode == "repeated"
  let cut = if doubled { n * 9 / 10 } else { n * 901 / 1000 }
  for i in 0..<n {
    let j = (i.to_int64() * stride.to_int64() % n.to_int64()).to_int()
    let x = if mode == "outlier" && j == n - 1 {
      1.0e6
    } else {
      (if j < cut { 10.0 } else { 1000.0 }) + j.to_double() / n.to_double()
    }
    d.add(x, weight=if mode == "weighted" { 2.0 } else { 1.0 })
    if mode == "repeated" {
      d.add(x)
    }
  }
  let exact = 10.9 - 0.9 / n.to_double() + (if doubled { 99.0 } else { 0.0 })
  let estimate = d.quantile(0.9)
  let raw = d.to_bytes()
  let restored = @tdigest.TDigest::from_bytes(raw)
  let after = restored.quantile(0.9)
  let cdf = restored.cdf(500.0)
  let bytes = raw.length()
  println(
    "\{mode},\{n},\{stride},\{exact},\{estimate},\{after},\{cdf},\{bytes}",
  )
}

///|
fn main {
  println("mode,n,stride,exact,p90,restored,cdf500,bytes")
  try {
    for n in [10000, 100000, 1000000] {
      for mode in ["control", "outlier"] {
        trial(n, 7919, mode)
      }
      for stride in [1, 3, 7919, n - 1] {
        for mode in ["weighted", "repeated"] {
          trial(n, stride, mode)
        }
      }
    }
  } catch {
    e => abort(e.to_string())
  }
}
