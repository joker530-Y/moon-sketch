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
assert.deepEqual((await load("compare.mjs")).compare(), [
  "465.26987",
  "10.89978",
]);
console.log("Gateway replay and both million-sample P90 estimates passed");
