///|
/// One instance per reporting interval. No raw request log is retained.
struct Window {
  users : @hll.HyperLogLog
  routes : @cms.HeavyHitter
  latency : @tdigest.TDigest
  mut requests : UInt64
  mut failures : UInt64
  mut slow : UInt64
}

///|
#export_name("new_window")
pub fn new_window() -> Window {
  {
    users: @hll.HyperLogLog::new(12),
    routes: @cms.HeavyHitter::new(3, 4096, 4, compact=true),
    latency: @tdigest.TDigest::new(),
    requests: 0UL,
    failures: 0UL,
    slow: 0UL,
  } catch {
    e => abort(e.to_string())
  }
}

///|
#export_name("observe")
pub fn observe(
  w : Window,
  route : String,
  visitor : String,
  status : Int32,
  ms : Double,
) -> Bool {
  if status < 100 ||
    status > 599 ||
    ms < 0.0 ||
    !ms.is_finite() ||
    route.length() == 0 ||
    visitor.length() == 0 {
    return false
  }
  w.latency.add(ms) catch {
    _ => return false
  }
  w.routes.observe(route)
  w.users.add_string(visitor)
  w.requests += 1UL
  if status >= 500 {
    w.failures += 1UL
  }
  if ms > 250.0 {
    w.slow += 1UL
  }
  true
}

///|
#export_name("report")
pub fn report(w : Window) -> String {
  if w.requests == 0UL {
    return "{\"requests\":0}"
  }
  let top : Array[Json] = []
  for pair in w.routes.top_k() {
    let (route, count) = pair
    top.push({
      "route": Json::string(route),
      "estimatedRequests": Json::number(count.to_double()),
    })
  }
  let (p95, p99) = (w.latency.quantile(0.95), w.latency.quantile(0.99)) catch {
    _ => abort("missing latency for nonempty window")
  }
  let result : Json = {
    "requests": Json::number(w.requests.to_double()),
    "serverErrors": Json::number(w.failures.to_double()),
    "over250ms": Json::number(w.slow.to_double()),
    "estimatedVisitors": Json::number(w.users.count()),
    "p95Ms": Json::number(p95),
    "p99Ms": Json::number(p99),
    "topRoutes": Json::array(top),
  }
  result.stringify()
}
