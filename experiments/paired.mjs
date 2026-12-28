// Both checkouts must already contain the JS release build.
import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import assert from 'node:assert/strict';

const [, , reference, output] = process.argv;
const base = resolve(reference);
assert.equal(
  execFileSync('git', ['rev-parse', 'HEAD'], { cwd: base, encoding: 'utf8' }).trim(),
  'da0bf30254b787264f31ef674291792b88b8d688',
);
const data = [];
const names = ['bloom', 'cms', 'digest', 'hll'];
for (let trial = 0; trial < 4; trial++) {
  for (let i = 0; i < names.length; i++) {
    const name = names[(trial + i) % names.length];
    const variants = trial % 2 ? ['current', 'base'] : ['base', 'current'];
    for (const version of variants) {
      const cwd = version === 'base' ? base : process.cwd();
      const row = JSON.parse(
        execFileSync(
          process.execPath,
          ['--expose-gc', 'experiments/perf.mjs', name, '1000000', String(trial + 1)],
          { cwd, encoding: 'utf8' },
        ),
      );
      data.push({
        version,
        trial: trial + 1,
        name,
        write: row.writesPerSecond,
        read: row.readsPerSecond,
        peakBytes: row.after.peak,
        retainedBytes: row.retained,
        checksum: row.checksum,
      });
    }
    if (name !== 'digest') assert.equal(data.at(-1).checksum, data.at(-2).checksum);
  }
  console.log('paired trial', trial + 1);
}
const columns = Object.keys(data[0]);
writeFileSync(
  output,
  [columns.join(','), ...data.map((r) => columns.map((k) => r[k]).join(','))].join('\n') + '\n',
);
