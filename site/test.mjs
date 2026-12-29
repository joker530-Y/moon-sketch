import assert from "node:assert/strict";
import { pathToFileURL } from "node:url";
import { join } from "node:path";
const load = (name) => import(pathToFileURL(join(process.argv[2], name)));
const g = await load("gateway.mjs");
const { default: sample } = await load("sample.mjs");
const state = g.new_window();
for (const r of sample)
  assert.ok(g.observe(state, r.route, r.visitor, r.status, r.ms));
const v = JSON.parse(g.report(state));
assert.deepEqual(
  [v.requests, v.serverErrors, v.over250ms, v.p95Ms, v.p99Ms],
  [4, 1, 1, 301, 308.2],
);
const counts = [];
assert.deepEqual((await load("compare.mjs")).compare((n) => counts.push(n)), [
  "465.26987",
  "10.89978",
]);
assert.deepEqual(counts, Array.from({ length: 20 }, (_, i) => (i + 1) * 100000));
console.log("Gateway replay and both million-sample P90 estimates passed");
