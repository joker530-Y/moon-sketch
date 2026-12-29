import { readFileSync } from "node:fs";
import { createInterface } from "node:readline";
import assert from "node:assert/strict";
import * as m from "../../_build/pages/study-0.2.0.mjs";

const shards = Array.from({ length: 2 }, () => ({
  h: m.hll_new(), c: m.cms_new(8192, true), d: m.digest_new(),
}));
let rows = 0;
for await (const line of createInterface({ input: process.stdin, crlfDelay: Infinity })) {
  const [key, seconds] = line.split(",");
  const { h, c, d } = shards[rows++ % 2];
  m.hll_add(h, key);
  m.cms_add(c, key);
  m.digest_add(d, Number(seconds));
}
const [{ h, c, d }, other] = shards;
m.hll_merge(h, other.h);
m.cms_merge(c, other.c);
m.digest_merge(d, other.d);

// Consult the exact key set only after merging. CMS cannot enumerate keys.
const counts = JSON.parse(readFileSync(process.argv[2], "utf8"));
let extra = 0, exact = 0;
for (const [key, n] of counts) {
  const diff = m.cms_query(c, key) - n;
  assert.ok(diff >= 0);
  extra += diff;
  if (!diff) exact++;
}
const [route, count] = counts[0];
const p99 = m.digest_query(d, 0.99);
assert.ok(Number.isFinite(p99) && p99 >= 1 && p99 <= 86400);
console.log(JSON.stringify({
  rows, hll_routes: m.hll_query(h), p99_seconds: p99,
  hottest: { route, count, estimate: m.cms_query(c, route) },
  cms_exact_keys: exact, cms_total_overcount: extra,
  snapshot_bytes: { hll: m.hll_snapshot(h), cms: m.cms_snapshot(c), digest: m.digest_snapshot(d) },
}));
