// Node handles transport. The MoonBit consumer owns the entire window.
import { createServer } from 'node:http';
import { once } from 'node:events';
import { createInterface } from 'node:readline';
import { performance } from 'node:perf_hooks';
import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';

const [, , build, mode] = process.argv;
if (!build || !['--stdin', '--live', '--test'].includes(mode)) {
  throw new Error('Usage: node gateway.mjs PATH_TO_GATEWAY_JS --stdin|--live|--test');
}
const lib = await import(pathToFileURL(resolve(build)));
function window() {
  const state = lib.new_window();
  let rejected = 0;
  return {
    record(row) {
      // Accept normalized templates, never echo a raw URL or visitor ID.
      if (
        typeof row?.route !== 'string' ||
        !/^\/[a-zA-Z_:/-]{1,80}$/.test(row.route) ||
        typeof row.visitor !== 'string' ||
        !row.visitor.length ||
        row.visitor.length > 128 ||
        !Number.isInteger(row.status) ||
        row.status < 100 ||
        row.status > 599 ||
        !Number.isFinite(row.ms) ||
        !lib.observe(state, row.route, row.visitor, row.status, row.ms)
      ) {
        rejected++;
      }
    },
    summary() {
      return { ...JSON.parse(lib.report(state)), rejected };
    },
  };
}

async function replay(lines) {
  const w = window();
  for await (const line of lines) {
    let row;
    try {
      row = JSON.parse(line);
    } catch {
      row = null;
    }
    w.record(row);
  }
  return w.summary();
}

async function live() {
  const w = window();
  const server = createServer((req, res) => {
    const start = performance.now();
    const route =
      req.url === '/orders' ? '/orders' : req.url === '/catalog' ? '/catalog' : '/missing';
    const status = route === '/missing' ? 404 : route === '/orders' ? 503 : 200;
    res.once('finish', () => {
      w.record({ route, visitor: req.headers['x-visitor'], status, ms: performance.now() - start });
    });
    res.writeHead(status);
    if (route === '/orders') setTimeout(() => res.end(), 15);
    else res.end();
  });
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  try {
    const origin = 'http://127.0.0.1:' + server.address().port;
    for (let i = 0; i < 200; i++) {
      const path = i % 10 === 0 ? '/missing' : i % 5 === 0 ? '/orders' : '/catalog';
      const response = await fetch(origin + path, { headers: { 'x-visitor': 'v' + (i % 40) } });
      await response.arrayBuffer();
    }
    return w.summary();
  } finally {
    await new Promise((done) => server.close(done));
  }
}

if (mode === '--stdin') {
  console.log(
    JSON.stringify(await replay(createInterface({ input: process.stdin, crlfDelay: Infinity }))),
  );
} else {
  const result = await live();
  if (mode === '--test') {
    assert.equal(result.requests, 200);
    assert.equal(result.serverErrors, 20);
    assert.equal(result.rejected, 0);
    assert.ok(Math.abs(result.estimatedVisitors - 40) < 2);
    assert.deepEqual(result.topRoutes[0], { route: '/catalog', estimatedRequests: 160 });
    assert.ok(result.p99Ms >= result.p95Ms && result.p95Ms > 0);
    const event = { route: '/orders/:id', visitor: 'anon', status: 200, ms: 250 };
    const rows = [
      event,
      { ...event, ms: 251, status: 502 },
      { ...event, ms: -1 },
      { ...event, route: '/orders/123' },
      { ...event, status: 4294967496 },
    ];
    const sample = await replay(['invalid', ...rows.map((x) => JSON.stringify(x))]);
    assert.equal(sample.requests, 2);
    assert.equal(sample.over250ms, 1);
    assert.equal(sample.serverErrors, 1);
    assert.equal(sample.rejected, 4);
    assert.ok(Math.abs(sample.p99Ms - 250.99) < 1e-9);
    assert.deepEqual(await replay([]), { requests: 0, rejected: 0 });
    assert.ok(!JSON.stringify(sample).includes('anon'));
  }
  console.log(JSON.stringify(result));
}
