import assert from 'node:assert/strict';
import { resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
const load = root => import(pathToFileURL(resolve(root, '_build/js/release/build/cmd/study/study.js')));
const versions = await Promise.all([load(process.argv[2]), load('.')]);
let checked=0;
for (const batch of [1, 2, 8, 64, 800]) {
  const states = versions.map(m => m.digest_new());
  for (let i=1; i<=4000; ++i) {
    const x = i % 5 === 0 ? 0 : (i*7919)%997;
    versions.forEach((m,j)=>m.weighted(states[j], x, [0.25,1,2,1.5][i%4]));
    if (i%batch) continue;
    const results = versions.map((m,j)=>{
      const d=states[j];
      const raw=m.snapshot(d);
      const restored=versions[1-j].restore(raw);
      assert.equal(versions[1-j].snapshot(restored),raw);
      return [raw,m.digest_query(d,0.99),m.digest_cdf(d,50)];
    });
    assert.ok(JSON.stringify(results[0])===JSON.stringify(results[1]), 'batch='+batch+' i='+i);
    ++checked;
  }
}
console.log('Identical weighted checkpoints:',checked);
