import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
const m = await import(pathToFileURL(resolve(process.argv[2],
  '_build/js/release/build/cmd/study/study.js')));
const sample = i => 10 / Math.sqrt((((i * 7919) % 1000000) + 0.5) / 1000000);
const d = m.digest_new();
for (let i = 0; i < 1000000; ++i) m.digest_add(d, sample(i));
m.digest_flush(d);
const initial = m.snapshot(d);
function run(batch, length) {
  const s = m.restore(initial);
  let checksum = 0;
  const begin = performance.now();
  for (let i = 0; i < length; ++i) {
    m.digest_add(s, sample(i));
    if ((i + 1) % batch === 0) checksum += m.digest_query(s, 0.99);
  }
  const ms = performance.now() - begin;
  return { batch, length, ms, checksum, payload: m.digest_payload(s) };
}
// One cadence per fresh VM. Preserve the original shared-VM protocol
// when no fourth argument is provided for historical reproductions.
if (process.argv[4] !== undefined) {
  const batch = Number(process.argv[4]);
  if (![1, 8, 64].includes(batch)) throw Error('invalid cadence');
  run(batch, 8192);
  global.gc();
  console.log(JSON.stringify([run(batch, 32768)]));
} else {
  shared();
}

function shared() {
  for (const b of [1, 8, 64]) run(b, 8192);
  const order = [1, 8, 64];
  const rows = [];
  for (let i = 0; i < 3; ++i) {
    global.gc();
    rows.push(run(order[(i + Number(process.argv[3])) % 3], 32768));
  }
  console.log(JSON.stringify(rows));
}
