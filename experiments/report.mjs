import { names, tables } from './config.mjs';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';

const [, , source, out] = process.argv;
const load = (name) => JSON.parse(readFileSync(source + '/' + name + '.json', 'utf8'));
const env = load('environment'),
  perf = load('performance'),
  accuracy = load('accuracy');
const { sizes, repeats } = env;
const seeds = repeats === 1 ? 1 : 3;
const unique = (values) => [...new Set(values)];
const median = (a) => a.slice().sort((a, b) => a - b)[Math.floor(a.length / 2)];
const fixed = (value, d = 2) => value.toFixed(d);
const pct = (ratio) => fixed(100 * ratio, 4) + '%';
const max = (rows, field) => Math.max(...rows.map((r) => r[field]));
const min = (rows, field) => Math.min(...rows.map((r) => r[field]));
const med = (rows, field) => median(rows.map((r) => r[field]));
assert.equal(perf.length, sizes.length * repeats * names.length);
assert.equal(accuracy.length, sizes.length * seeds * (76 + 2 * Object.keys(tables).length));
assert.equal(unique(perf.map((x) => [x.name, x.n, x.repetition].join())).length, perf.length);
assert.equal(
  unique(
    accuracy.map((x) => [x.type, x.variant, x.n, x.seed, x.dist, x.order, x.shards, x.q].join()),
  ).length,
  accuracy.length,
);
const lines = [
  '# JS Release 实验结果',
  '',
  env.cpu + ' · ' + env.platform + ' ' + env.arch + ' · Node ' + env.node + ' · ' + env.moon,
  '',
  '见[实验方法](../README.md)。吞吐量与内存均取 ' +
    repeats +
    ' 轮中位数，方括号为写入吞吐量最小值和最大值。精度按 ' +
    seeds +
    ' 个种子汇总。',
  '',
];
for (const n of [...sizes].reverse()) {
  lines.push(
    '## ' + n.toLocaleString('en-US') + ' 条事件',
    '',
    '| 实现 | 写入 M/s [范围] | 查询 M/s | 留存 KiB | 峰值 RSS MiB | 逻辑载荷 B | 快照 B | 四分片合并 ms |',
    '|---|---:|---:|---:|---:|---:|---:|---:|',
  );
  for (const name of names) {
    const rows = perf.filter((x) => x.n === n && x.name === name);
    assert.equal(rows.length, repeats);
    for (const r of rows) {
      assert.ok(r.writeMs > 0 && r.readMs > 0 && r.after.peak >= r.before.peak);
      assert.equal(
        r.retained,
        r.after.heapUsed + r.after.external - r.before.heapUsed - r.before.external,
      );
    }
    const field = 'writesPerSecond';
    const write = [med, min, max].map((f) => fixed(f(rows, field) / 1e6));
    lines.push(
      '| ' +
        [
          name,
          write[0] + ' [' + write[1] + ', ' + write[2] + ']',
          fixed(med(rows, 'readsPerSecond') / 1e6, 4),
          fixed(med(rows, 'retained') / 1024, 1),
          fixed(median(rows.map((x) => x.after.peak)) / 1048576, 1),
          rows[0].payload ?? '—',
          rows[0].snapshot ?? '—',
          rows[0].mergeMs == null ? '—' : fixed(med(rows, 'mergeMs'), 4),
        ].join(' | ') +
        ' |',
    );
  }
  const a = accuracy.filter((x) => x.n === n);
  const members = a.filter((x) => x.type === 'membership');
  assert.equal(members.length, seeds);
  lines.push(
    '',
    '最大误判率为 Bloom ' +
      pct(max(members, 'bloomFP')) +
      '、Cuckoo ' +
      pct(max(members, 'cuckooFP')) +
      '。HLL 最大相对误差为 ' +
      pct(max(members, 'relativeError')) +
      '。',
    '',
    '| 分布 | CMS 逐键求和高估中位数 | 最大单键高估次数 | 最低 P@10 / R@10 | 计入并列最低命中率 |',
    '|---|---:|---:|---:|---:|',
  );
  for (const variant of Object.keys(tables))
    for (const dist of ['uniform', 'zipf']) {
      const rows = a.filter(
        (x) => x.type === 'frequency' && x.dist === dist && x.variant === variant,
      );
      assert.equal(rows.length, seeds);
      lines.push(
        '| ' +
          [
            variant + ' / ' + dist,
            pct(med(rows, 'excessRatio')),
            max(rows, 'worst'),
            pct(min(rows, 'precisionAt10')),
            pct(min(rows, 'tieAwareHits')),
          ].join(' | ') +
          ' |',
      );
    }
  lines.push(
    '',
    '| 延迟分布 | P90 最大相对误差 | P99 最大相对误差 | P99.9 最大相对误差 | 最大秩误差 | 最大 CDF 绝对误差 |',
    '|---|---:|---:|---:|---:|---:|',
  );
  for (const dist of ['uniform', 'pareto', 'lognormal', 'bimodal', 'ties']) {
    const rows = a.filter((x) => x.type === 'digest' && x.dist === dist);
    assert.equal(rows.length, seeds * 5 * (dist === 'pareto' ? 7 : 2));
    const tail = (q) =>
      pct(
        max(
          rows.filter((x) => x.q === q),
          'relativeError',
        ),
      );
    lines.push(
      '| ' +
        [
          dist,
          tail(0.9),
          tail(0.99),
          tail(0.999),
          pct(max(rows, 'rankError')),
          pct(max(rows, 'cdfError')),
        ].join(' | ') +
        ' |',
    );
  }
  const worst = a
    .filter((r) => r.type === 'digest')
    .sort((x, y) => y.relativeError - x.relativeError)[0];
  lines.push(
    '',
    '最大相对误差见 ' +
      worst.dist +
      '，q=' +
      worst.q +
      '，seed=' +
      worst.seed +
      '，' +
      worst.shards +
      ' 分片，' +
      worst.order +
      ' 顺序。精确值 ' +
      fixed(worst.exact, 4) +
      '，估计值 ' +
      fixed(worst.estimate, 4) +
      '，秩误差 ' +
      pct(worst.rankError) +
      '。',
    '',
  );
}
function csv(name, rows) {
  const fields = unique(rows.flatMap(Object.keys));
  const records = rows.map((row) => fields.map((k) => row[k] ?? '').join(','));
  writeFileSync(out + '/' + name + '.csv', [fields.join(','), ...records].join('\n') + '\n');
}
mkdirSync(out, { recursive: true });
csv(
  'performance',
  perf.map(({ before, after, ...rest }) => ({
    ...rest,
    ...Object.fromEntries(
      ['before', 'after'].flatMap((key, i) =>
        Object.entries([before, after][i]).map(([k, v]) => [key + '_' + k, v]),
      ),
    ),
  })),
);
csv('accuracy', accuracy);
writeFileSync(out + '/environment.json', JSON.stringify(env, null, 2) + '\n');
writeFileSync(out + '/results.md', lines.join('\n'));
