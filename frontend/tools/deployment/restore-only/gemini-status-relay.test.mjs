import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { once } from 'node:events';
import { createHash } from 'node:crypto';
import { createStatusRelay, statusCategory } from './gemini-status-relay.mjs';

const model = 'gemini-3.5-flash-lite';
const path = `/v1beta/models/${model}:generateContent`;
const sentinel = 'LOCAL-ONLY-SECRET-SENTINEL';
const payload = JSON.stringify({ contents: [{ parts: [{ text: sentinel }] }],
  generationConfig: { temperature: 0.2, maxOutputTokens: 4096,
    responseMimeType: 'application/json', responseSchema: { type: 'OBJECT' } } });
async function listen(server) {
  server.listen(0, '127.0.0.1'); await once(server, 'listening'); return server.address().port;
}
function send(port, { method = 'POST', url = path, body = payload } = {}) {
  return new Promise((resolve, reject) => {
    const req = http.request({ hostname: '127.0.0.1', port, method, path: url,
      headers: { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body), 'x-goog-api-key': sentinel,
        Authorization: `Bearer ${sentinel}`, Cookie: sentinel } }, (res) => {
      const chunks = []; res.on('data', c => chunks.push(c));
      res.on('end', () => resolve({ status: res.statusCode, body: Buffer.concat(chunks).toString(), retryAfter: res.headers['retry-after'] }));
    });
    req.on('error', reject); req.end(body);
  });
}
async function fixture(t, handler, options = {}) {
  const upstream = http.createServer(handler);
  const stubPort = await listen(upstream);
  const records = [];
  const relay = createStatusRelay({ model, stubPort, record: e => records.push(e), ...options });
  const port = await listen(relay);
  t.after(async () => {
    relay.closeAllConnections(); upstream.closeAllConnections();
    await Promise.all([new Promise(r => relay.close(r)), new Promise(r => upstream.close(r))]);
  });
  return { port, records };
}
for (const status of [200, 400, 401, 403, 404, 429, 503, 307]) {
  test(`stub HTTP ${status}: exact status, safe category, no sensitive log fields`, async t => {
    let calls = 0;
    const f = await fixture(t, (req, res) => {
      calls++;
      assert.equal(req.url, path);
      assert.equal(req.headers['x-goog-api-key'], sentinel);
      assert.equal(req.headers.authorization, undefined);
      assert.equal(req.headers.cookie, undefined);
      let body = ''; req.on('data', c => body += c);
      req.on('end', () => { assert.equal(body, payload); res.writeHead(status, { Location: 'https://invalid.example/', 'Retry-After': '120' }); res.end(sentinel); });
    });
    const result = await send(f.port);
    assert.equal(result.status, status);
    assert.equal(result.body, sentinel);
    assert.equal(result.retryAfter, '120');
    assert.equal(calls, 1);
    assert.equal(f.records.length, 1);
    assert.equal(f.records[0].httpStatus, status);
    assert.equal(f.records[0].category, statusCategory(status));
    assert.deepEqual(Object.keys(f.records[0]).sort(), ['category', 'elapsedMs', 'httpStatus', 'requestId']);
    assert.ok(!JSON.stringify(f.records).includes(sentinel));
  });
}
test('concurrent/repeated requests forward once, with no automatic retry', async t => {
  let calls = 0;
  const f = await fixture(t, (req, res) => { calls++; req.resume(); setTimeout(() => res.end('{}'), 15); });
  const results = await Promise.all([send(f.port), send(f.port)]);
  assert.deepEqual(results.map(r => r.status).sort(), [200, 409]);
  assert.equal((await send(f.port)).status, 409);
  assert.equal(calls, 1);
});
test('unapproved path, method, model, query and oversized body never dispatch', async t => {
  let calls = 0;
  const f = await fixture(t, (req, res) => { calls++; res.end('{}'); });
  for (const options of [{ method: 'GET' }, { url: '/v1beta/models/other:generateContent' },
    { url: path + '?key=not-allowed' }, { body: 'x'.repeat(128 * 1024 + 1) }]) {
    assert.ok([404, 413].includes((await send(f.port, options)).status));
  }
  assert.equal(calls, 0); assert.equal(f.records.length, 0);
});
test('reservation failure prevents upstream activity', async t => {
  let calls = 0;
  const f = await fixture(t, (req, res) => { calls++; res.end('{}'); }, { reserve: () => { throw new Error(sentinel); } });
  assert.equal((await send(f.port)).status, 409);
  assert.equal(calls, 0); assert.equal(f.records.length, 0);
});
test('timeout records only a fixed category; does not retry', async t => {
  const f = await fixture(t, req => req.resume(), { stubTimeoutMs: 25 });
  assert.equal((await send(f.port)).status, 504);
  assert.equal(f.records[0].category, 'UPSTREAM_TIMEOUT');
  assert.equal(f.records[0].httpStatus, null);
});
test('connection failure is sanitised', async t => {
  const f = await fixture(t, req => req.socket.destroy(new Error(sentinel)));
  assert.equal((await send(f.port)).status, 502);
  assert.equal(f.records[0].category, 'TRANSPORT_FAILURE');
  assert.ok(!JSON.stringify(f.records).includes(sentinel));
});
test('oversized upstream response is bounded', async t => {
  const f = await fixture(t, (req, res) => { req.resume(); res.end('x'.repeat(8 * 1024 * 1024 + 1)); });
  assert.equal((await send(f.port)).status, 502);
  assert.equal(f.records[0].category, 'RESPONSE_TOO_LARGE');
});
test('stub mode cannot select a remote host or mix live/stub modes', () => {
  assert.throws(() => createStatusRelay({ model }));
  assert.throws(() => createStatusRelay({ model, stubPort: 0 }));
  assert.throws(() => createStatusRelay({ model, live: true, stubPort: 12345 }));
  assert.throws(() => createStatusRelay({ model: '../other', stubPort: 12345 }));
});
test('exact approved prompt and unchanged envelope required before dispatch', async t => {
  let calls = 0;
  const f = await fixture(t, (req, res) => { calls++; req.resume(); res.end('{}'); },
    { approvedPromptSha256: createHash('sha256').update(sentinel).digest('hex') });
  assert.equal((await send(f.port, { body: payload.replace(sentinel, 'not-approved') })).status, 400);
  const extra = JSON.parse(payload); extra.contents[0].parts.push({ text: 'not-approved' });
  assert.equal((await send(f.port, { body: JSON.stringify(extra) })).status, 400);
  assert.equal(calls, 0);
  assert.equal((await send(f.port)).status, 200);
  assert.equal(calls, 1);
});
