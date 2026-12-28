import { execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import os from 'node:os';
import { fileURLToPath } from 'node:url';

const smoke = process.argv.includes('--smoke');
const dir = process.argv[2];
if (!dir || dir.startsWith('--'))
  throw new Error('Usage: node experiments/run.mjs OUTPUT_DIR [--smoke]');
mkdirSync(dir, { recursive: true });
const sizes = smoke ? [10000] : [10000, 100000, 1000000];
const repeats = smoke ? 1 : 5;
const names = ['set', 'bloom', 'cuckoo', 'hll', 'map', 'cms', 'sorted', 'digest'];
const rows = [];
const write = (file, data) => writeFileSync(dir + '/' + file, JSON.stringify(data, null, 2) + '\n');
const run = (script, ...args) =>
  JSON.parse(
    execFileSync(
      process.execPath,
      ['--expose-gc', fileURLToPath(new URL(script, import.meta.url)), ...args.map(String)],
      { encoding: 'utf8' },
    ),
  );
write('environment.json', {
  node: process.version,
  v8: process.versions.v8,
  platform: process.platform,
  arch: process.arch,
  cpu: os.cpus()[0].model,
  ram: os.totalmem(),
  sizes,
  repeats,
  moon: execFileSync('moon', ['version'], { encoding: 'utf8' }).trim(),
});
for (const n of sizes) {
  for (let i = 0; i < repeats; ++i) {
    // Rotate execution order to reduce bias from system load and temperature.
    for (let j = 0; j < names.length; ++j) {
      const name = names[(i * 3 + j) % names.length];
      rows.push(run('perf.mjs', name, n, i + 1));
    }
    write('performance.json', rows);
    console.log('performance', n, i + 1, '/', repeats);
  }
}
const accuracy = [];
for (const n of sizes) {
  for (const seed of smoke ? [17] : [17, 43, 97]) {
    accuracy.push(...run('accuracy.mjs', n, seed));
    write('accuracy.json', accuracy);
    console.log('accuracy', n, seed);
  }
}
