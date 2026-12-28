import { tables } from './config.mjs';
import assert from 'node:assert/strict';
import * as m from '../_build/js/release/build/cmd/study/study.js';
const n = Number(process.argv[2]),
  seed = Number(process.argv[3]);
const rows = [];
const record = (data) => rows.push({ n, seed, ...data });
function random(initial) {
  let x = initial;
  return () => {
    x ^= x << 13;
    x ^= x >>> 17;
    x ^= x << 5;
    return ((x >>> 0) + 0.5) / 4294967296;
  };
}
// The oracle uses sorted raw doubles, type 7 quantiles and both empirical
// ranks at the estimate. Ties cover an interval of admissible ranks.
function bound(a, x, upper) {
  let lo = 0,
    hi = a.length;
  while (lo < hi) {
    const mid = (lo + hi) >>> 1;
    if (a[mid] < x || (upper && a[mid] === x)) lo = mid + 1;
    else hi = mid;
  }
  return lo;
}
function latency(dist, generate) {
  const rng = random(seed);
  const xs = Float64Array.from({ length: n }, () => generate(rng(), rng));
  const sorted = xs.slice().sort();
  const configs = [
    [1, 'random'],
    [4, 'random'],
  ];
  if (dist === 'pareto')
    configs.push([2, 'random'], [8, 'random'], [16, 'random'], [1, 'asc'], [1, 'desc']);
  for (const [shards, order] of configs) {
    const parts = Array.from({ length: shards }, () => m.digest_new());
    for (let i = 0; i < n; ++i) {
      const x = order === 'random' ? xs[i] : sorted[order === 'asc' ? i : n - 1 - i];
      m.digest_add(parts[i % shards], x);
    }
    const d = shards === 1 ? parts[0] : m.digest_new();
    for (const p of parts) {
      m.digest_flush(p);
      if (shards !== 1) m.digest_merge(d, p);
    }
    assert.equal(m.digest_query(d, 0), sorted[0]);
    assert.equal(m.digest_query(d, 1), sorted[n - 1]);
    let prev = -Infinity;
    for (const q of [0.5, 0.9, 0.95, 0.99, 0.999]) {
      const idx = q * (n - 1),
        j = Math.floor(idx);
      const exact = sorted[j] + (idx - j) * (sorted[j + 1] - sorted[j]);
      const estimate = m.digest_query(d, q);
      assert.ok(Number.isFinite(estimate) && estimate >= prev);
      prev = estimate;
      const lo = bound(sorted, estimate, false) / n,
        hi = bound(sorted, estimate, true) / n;
      const rankError = Math.max(0, lo - q, q - hi);
      // Regression guards for these fixtures, not distribution-free guarantees.
      assert.ok(rankError < 0.03, JSON.stringify({ n, seed, dist, order, shards, q, rankError }));
      if (dist === 'ties') assert.ok(Math.abs(estimate - exact) < 1e-7);
      if (dist === 'bimodal' && q === 0.9) assert.ok(Math.abs(estimate / exact - 1) < 0.02);
      const cdf = m.digest_cdf(d, exact);
      assert.ok(cdf >= 0 && cdf <= 1);
      const mid = (bound(sorted, exact, false) + bound(sorted, exact, true)) / (2 * n);
      record({
        type: 'digest',
        dist,
        shards,
        order,
        q,
        exact,
        estimate,
        rankError,
        relativeError: Math.abs(estimate / exact - 1),
        cdf,
        cdfError: Math.abs(cdf - mid),
      });
    }
  }
}
function membership() {
  const set = new Set(),
    rng = random(seed);
  const b = m.bloom_new(n),
    c = m.cuckoo_new(n),
    h = m.hll_new();
  let rejected = 0;
  for (let i = 0; i < n; ++i) {
    const k = String(Math.floor(rng() * 4294967296));
    set.add(k);
    m.bloom_add(b, k);
    if (!m.cuckoo_add(c, k)) rejected++;
    m.hll_add(h, k);
  }
  assert.equal(rejected, 0);
  for (const k of set) assert.ok(m.bloom_query(b, k) && m.cuckoo_query(c, k));
  let bf = 0,
    cf = 0;
  for (let i = 0; i < n; ++i) {
    const k = 'absent:' + seed + ':' + i;
    bf += Number(m.bloom_query(b, k));
    cf += Number(m.cuckoo_query(c, k));
  }
  const estimate = m.hll_query(h);
  assert.ok(bf / n < 0.025 && cf / n < 0.005);
  assert.ok(Math.abs(estimate / set.size - 1) < 0.08);
  record({
    type: 'membership',
    exact: set.size,
    estimate,
    relativeError: Math.abs(estimate / set.size - 1),
    bloomFP: bf / n,
    cuckooFP: cf / n,
    rejected,
  });
}
// Inverse CDF sampling over a finite Zipf vocabulary.
function frequencies(zipf, variant) {
  const rng = random(seed),
    domain = Math.min(100000, n / 2);
  const cumulative = new Float64Array(domain);
  let sum = 0;
  for (let i = 0; i < domain; ++i) cumulative[i] = sum += 1 / Math.pow(i + 1, 1.1);
  const counts = new Map(),
    s = m.cms_new(...tables[variant]),
    h = m.top_new(...tables[variant]);
  for (let i = 0; i < n; ++i) {
    const k = String(zipf ? bound(cumulative, rng() * sum, false) : Math.floor(rng() * domain));
    counts.set(k, (counts.get(k) ?? 0) + 1);
    m.cms_add(s, k);
    m.top_add(h, k);
  }
  let excess = 0,
    worst = 0;
  for (const [k, count] of counts) {
    const delta = m.cms_query(s, k) - count;
    assert.ok(delta >= 0);
    excess += delta;
    worst = Math.max(worst, delta);
  }
  const top = new Set(Array.from({ length: 10 }, (_, i) => m.top_key(h, i)));
  assert.equal(top.size, 10);
  const best = [...counts.entries()]
    .sort((a, b) => b[1] - a[1] || Number(a[0]) - Number(b[0]))
    .slice(0, 10);
  const threshold = best[9][1];
  const overlap = best.filter(([key]) => top.has(key)).length;
  const hits = [...top].filter((k) => counts.get(k) >= threshold).length;
  if (zipf) assert.ok(hits >= 8);
  record({
    type: 'frequency',
    variant,
    payload: m.cms_payload(s),
    dist: zipf ? 'zipf' : 'uniform',
    keys: counts.size,
    excessRatio: excess / n,
    worst,
    threshold,
    topKeys: [...top].join('|'),
    tieAwareHits: hits / 10,
    precisionAt10: overlap / top.size,
    recallAt10: overlap / best.length,
  });
}
latency('uniform', (u) => 1 + 99 * u);
latency('pareto', (u) => 10 / Math.sqrt(u));
latency('lognormal', (u, next) =>
  Math.exp(3 + Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * next())),
);
latency('bimodal', (u) => (u < 0.9 ? 10 + u : 1000 + u));
latency('ties', (u) => (u < 0.99 ? 10 : 1000));
if (!process.argv.includes('--digest-only')) {
  membership();
  for (const variant of Object.keys(tables)) {
    frequencies(false, variant);
    frequencies(true, variant);
  }
}
console.log(JSON.stringify(rows));
