import { tables } from './config.mjs';
import assert from 'node:assert/strict';
import { performance } from 'node:perf_hooks';
import { getHeapStatistics } from 'node:v8';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';
const m = await import(
  pathToFileURL(resolve(process.argv[5] ?? '.', '_build/js/release/build/cmd/study/study.js'))
);

// No oracle, input arrays or other sketches share the measured process.
const [, , variant, size, repetition] = process.argv;
const name = tables[variant] ? 'cms' : variant;
const n = Number(size);
const latency = name === 'digest' || name === 'sorted';
const counts = name === 'cms' || name === 'map';
const keys = Math.min(n, 100000);
const sample = (i) => 10 / Math.sqrt((((i * 7919) % n) + 0.5) / n);
const key = (i) => String(counts ? i % keys : i);
const make = (length) => {
  if (name === 'set') return new Set();
  if (name === 'map') return new Map();
  if (name === 'sorted') return new Float64Array(length);
  if (name === 'cms') return m.cms_new(...tables[variant]);
  return m[name + '_new'](n);
};
const add = m[name + '_add'];
const query = m[name + '_query'];
function fill(s, start, length) {
  for (let i = start; i < start + length; ++i) {
    if (name === 'sorted') s[i - start] = sample(i);
    else if (latency) add(s, sample(i));
    else if (name === 'set') s.add(key(i));
    else if (name === 'map') {
      const k = key(i);
      s.set(k, (s.get(k) || 0) + 1);
    } else if (add(s, key(i)) === false) throw new Error('insertion failed');
  }
  if (name === 'sorted') s.sort();
  if (name === 'digest') m.digest_flush(s);
}
function read(s, length, available) {
  let sum = 0;
  for (let i = 0; i < length; ++i) {
    const q = ((i % 999) + 1) / 1000;
    if (name === 'sorted') {
      const x = q * (s.length - 1),
        j = Math.floor(x);
      sum += s[j] + (s[j + 1] - s[j]) * (x - j);
    } else if (name === 'digest') sum += query(s, q);
    else if (name === 'hll') sum += query(s);
    else if (name === 'map') sum += s.get(key(i % available));
    else if (name === 'set') sum += s.has(key(i % available));
    else sum += Number(query(s, key(i % available)));
  }
  return sum;
}
function memory() {
  global.gc();
  global.gc();
  const { rss, heapUsed, external } = process.memoryUsage();
  return { rss, heapUsed, external, peak: process.resourceUsage().maxRSS * 1024 };
}
const queryStudy = process.argv.includes('--query-study');
function cdfBatch(s, length) {
  let sum = 0;
  for (let i = 0; i < length; i++) sum += m.digest_cdf(s, sample(i % n));
  return sum;
}
function interleave(s, length) {
  let sum = 0;
  for (let i = 0; i < length; i++) {
    m.digest_add(s, sample(i % n));
    sum += m.digest_query(s, 0.99);
  }
  return sum;
}
const queries = name === 'hll' ? 512 : latency ? 100000 : n;
function warmup() {
  const length = Math.min(20000, n);
  const s = make(length);
  fill(s, 0, length);
  read(s, Math.min(queries, 10000), length);
  if (queryStudy) {
    cdfBatch(s, 10000);
    interleave(s, 500);
  }
}
warmup();
const before = memory();
const allocatedStart = getHeapStatistics().total_allocated_bytes;
const state = make(n);
const start = performance.now();
fill(state, 0, n);
const writeMs = performance.now() - start;
const allocatedBytes = getHeapStatistics().total_allocated_bytes - allocatedStart;
const after = memory();
const t = performance.now();
const checksum = read(state, queries, n);
const readMs = performance.now() - t;
assert.ok(Number.isFinite(checksum) && checksum > 0);
if (['set', 'bloom', 'cuckoo'].includes(name)) assert.equal(checksum, n);
if (counts) assert.ok(checksum >= n);
const payload = m[name + '_payload']?.(state) ?? state.byteLength ?? null;
const snapshot = m[name + '_snapshot']?.(state) ?? null;
if (queryStudy) {
  const indexBytes = () => m.digest_index_bytes?.(state) ?? 0;
  const quantileBytes = indexBytes();
  const begin = performance.now();
  const cdfSum = cdfBatch(state, queries);
  const cdfMs = performance.now() - begin;
  const bothBytes = indexBytes();
  const hot = memory();
  const mixedStart = performance.now();
  const mixedSum = interleave(state, 5000);
  const mixedMs = performance.now() - mixedStart;
  assert.equal(indexBytes(), 0);
  console.log(
    JSON.stringify({
      n,
      queries,
      write: (n * 1000) / writeMs,
      read: (queries * 1000) / readMs,
      cdf: (queries * 1000) / cdfMs,
      mixed: 5000000 / mixedMs,
      quantileBytes,
      bothBytes,
      payload,
      snapshot,
      peakBytes: hot.peak,
      checksum,
      cdfSum,
      mixedSum,
    }),
  );
} else {
  // Merge stage comes last so its inputs do not inflate build memory.
  let mergeMs = null;
  const merge = m[name + '_merge'];
  if (merge) {
    const parts = Array.from({ length: 4 }, (_, i) => {
      const s = make(n);
      fill(s, (i * n) / 4, n / 4);
      return s;
    });
    const merged = make(n);
    const begin = performance.now();
    for (const part of parts) merge(merged, part);
    mergeMs = performance.now() - begin;
    assert.ok(read(merged, 10, n) > 0);
  }
  console.log(
    JSON.stringify({
      name: variant,
      n,
      repetition: Number(repetition),
      writeMs,
      queries,
      readMs,
      checksum,
      mergeMs,
      allocatedBytes: Number.isFinite(allocatedBytes) ? allocatedBytes : null,
      before,
      after,
      payload,
      snapshot,
      retained: after.heapUsed + after.external - before.heapUsed - before.external,
      writesPerSecond: (n * 1000) / writeMs,
      readsPerSecond: (queries * 1000) / readMs,
    }),
  );
}
