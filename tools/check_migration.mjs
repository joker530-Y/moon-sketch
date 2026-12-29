// Rehearse a coordinated cutover without changing the wire version in place.
import assert from 'node:assert/strict';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const load = root => import(pathToFileURL(resolve(root,
  '_build/js/release/build/cmd/study/study.js')));
const old = await load(process.argv[2]);
const next = await load(process.argv[3]);
const bytes = snapshot => Buffer.from(JSON.parse(snapshot).base64, 'base64');
const value = i => (i * 7919) % 997;
const writer = old.digest_new();
for (let i = 0; i < 4096; ++i) old.digest_add(writer, value(i));
const checkpoint = old.snapshot(writer);
assert.equal(bytes(checkpoint)[4], 3);
const upgraded = next.restore(checkpoint);
assert.equal(next.digest_query(upgraded, 0.99), old.digest_query(writer, 0.99));
assert.equal(next.snapshot(upgraded), checkpoint);

// Immutable checkpoint + ordered offsets are retained until rollback expires.
const journal = Array.from({length: 1024}, (_, i) => value(4096 + i));
for (const x of journal) {
  next.digest_add(upgraded, x);
  old.digest_add(writer, x); // reference old path without a cutover
}
const current = next.snapshot(upgraded);
assert.equal(bytes(current)[4], 4);
assert.equal(next.snapshot(next.restore(current)), current);
assert.throws(() => old.restore(current), /restore/);
const rollback = old.restore(checkpoint);
for (const x of journal) old.digest_add(rollback, x);
assert.equal(old.snapshot(rollback), old.snapshot(writer));
assert.equal(old.digest_query(rollback, 0.99), old.digest_query(writer, 0.99));
console.log('MTDG v3 read-only parity, v4 cutover, rejection and 1024-event rollback passed');
