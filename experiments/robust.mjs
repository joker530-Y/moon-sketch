import assert from 'node:assert/strict';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import * as current from '../_build/js/release/build/cmd/study/study.js';
const release = await import(pathToFileURL(resolve(process.argv[2],
  '_build/js/release/build/cmd/study/study.js')));
const result = { tiny: [], gaps: [], ties: [], bloom: [] };
for (const [version, m] of Object.entries({ release, current })) {
  for (const weight of [Number.MIN_VALUE, 1e-300, 0.25]) {
    const d = m.digest_new();
    m.weighted(d, 1, weight);
    m.weighted(d, 2, weight);
    for (const q of [0.01, 0.1, 0.5, 0.9]) {
      const estimate = m.digest_query(d, q);
      const expected = Math.min(2, Math.max(1, 0.5 + 2 * q));
      if (m === current) assert.equal(estimate, expected);
      result.tiny.push({ version, weight, q, expected, estimate: String(estimate) });
    }
  }
  for (const n of [10000, 1000000]) {
    for (const order of ['asc', 'desc', 'permuted']) {
      const index = i => order === 'asc' ? i : order === 'desc' ? n - 1 - i : i * 7919 % n;
      for (const k of n === 10000 ? [0, 1, 4, 5, 10, 20, 100] : [0, 5, 100, 1000, 10000]) {
        const d = m.digest_new();
        for (let i = 0; i < n; ++i) {
          const j = index(i);
          m.digest_add(d, j >= n - k ? 1e6 + j : (j < n * 0.901 ? 10 : 1000) + j / n);
        }
        const exact = 10 + 0.9 * (n - 1) / n;
        const p90 = m.digest_query(d, 0.9);
        const cdf = m.digest_cdf(d, 500);
        if (m === current) {
          assert.ok(Math.abs(p90 - exact) < 0.002, JSON.stringify({ n, k, order, p90 }));
          assert.ok(Math.abs(cdf - 0.901) < 1e-8);
        }
        const json = m.snapshot(d);
        const restored = current.restore(json);
        assert.equal(current.snapshot(restored), json);
        for (let r = 0; r < 2; ++r) {
          assert.equal(current.digest_query(restored, 0.9), p90);
          assert.equal(current.digest_cdf(restored, 500), cdf);
        }
        result.gaps.push({ version, n, order, k, exact, p90, error: Math.abs(p90 - exact), cdf });
      }
      for (const shards of [1, 4]) {
        const parts = Array.from({ length: shards }, () => m.digest_new());
        for (let i = 0; i < n; ++i) {
          const j = index(i);
          m.digest_add(parts[i % shards], Math.max(0, j - 0.9 * n + 1));
        }
        const d = m.digest_new();
        for (const part of parts) m.digest_merge(d, m.restore(m.snapshot(part)));
        const p899 = m.digest_query(d, 0.899);
        const cdf = m.digest_cdf(d, 0);
        if (m === current) {
          assert.equal(p899, 0);
          assert.ok(Math.abs(cdf - 0.45) < 1e-12);
        }
        result.ties.push({ version, n, order, shards, p899, cdf });
      }
    }
  }
  for (const n of [1, 2, 4, 6, 8, 10, 16, 32, 64, 128, 256, 1024]) {
    for (let seed = 0; seed < 10; ++seed) {
      const d = m.bloom_new(n);
      for (let i = 0; i < n; ++i) m.bloom_add(d, seed + ':' + i);
      for (let i = 0; i < n; ++i) assert.ok(m.bloom_query(d, seed + ':' + i));
      let fp = 0;
      for (let i = 0; i < 10000; ++i) {
        if (m.bloom_query(d, 'absent:' + seed + ':' + i)) ++fp;
      }
      result.bloom.push({ version, n, seed, bytes: m.bloom_payload(d), fp, probes: 10000 });
    }
  }
}
const bloomCounts = v => result.bloom.filter(r => r.version === v).map(r => r.fp);
assert.deepEqual(bloomCounts('release'), bloomCounts('current'));
console.log(JSON.stringify(result));
