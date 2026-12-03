import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { resolve, join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';
import { createHash, randomUUID } from 'node:crypto';
import { isDeepStrictEqual } from 'node:util';
import http from 'node:http';
import { once } from 'node:events';
import { createStatusRelay } from './gemini-status-relay.mjs';

assert.ok(process.env.APEX_PROMPT_PREVIEW, 'Select an explicitly verified native preview directory');
const preview = resolve(process.env.APEX_PROMPT_PREVIEW);
const tools = dirname(fileURLToPath(import.meta.url));
const run = resolve(preview, '../..');
const input = readFileSync(join(preview, 'runtime-oracle/phase4b-evidence.json'), 'utf8');
const oracle = readFileSync(join(preview, 'runtime-oracle/phase4b-provider-preview.txt'));
const approved = join(run, 'private/prompt-appraisal-contract-v2/provider-preview.txt');
const fingerprint = JSON.parse(input).fingerprint;
const classpath = join(preview, 'packaged-reader/BOOT-INF/classes') + ';' + join(preview, 'packaged-reader/BOOT-INF/lib/*');
const results = join(preview, 'regression-' + randomUUID());
mkdirSync(results);
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
function invoke(name, source) {
  const work = join(results, name); mkdirSync(work);
  const file = join(work, 'capture.json'); writeFileSync(file, source);
  const result = spawnSync('C:/Program Files/Java/jdk-21/bin/java.exe', ['--class-path', classpath,
    join(tools, 'AppraisalContractPreview.java'), file, work,
    join(preview, 'runtime-oracle/phase4b-provider-preview.txt'), approved, fingerprint], {
    cwd: work, encoding: 'utf8', timeout: 60000,
    env: { ...process.env, GEMINI_API_KEY: '', GEMINI_BASE_URL: 'http://127.0.0.1:9' },
  });
  writeFileSync(join(work, 'helper.log'), (result.stdout ?? '') + (result.stderr ?? ''));
  return { result, work };
}
test('native decimal scale and dates survive preview round trip byte for byte', () => {
  const { result, work } = invoke('native', input);
  assert.equal(result.status, 0, 'See private helper.log for failure');
  const actual = readFileSync(join(work, 'provider-preview.txt'));
  assert.deepEqual(actual, oracle);
  assert.equal(sha(actual), '3e4c28c1d6d2556b67bf7601e02ac4c20dc73ac3ce8f9e209c85e95c4f7e5cbe');
  const request = JSON.parse(readFileSync(join(work, 'request-envelope.json'), 'utf8'));
  assert.deepEqual(Buffer.from(request.contents[0].parts[0].text, 'utf8'), oracle);
  assert.deepEqual(request.generationConfig.responseSchema.required,
    ['performanceSummary', 'keyStrengths', 'areasForImprovement', 'performanceTrend', 'informationGaps']);
});
test('lossy generic JSON conversion is rejected rather than silently approved', () => {
  const normalised = JSON.stringify(JSON.parse(input));
  assert.ok(isDeepStrictEqual(JSON.parse(normalised), JSON.parse(input)), 'Values deliberately remain equal');
  const { result, work } = invoke('lost-scale', normalised);
  assert.notEqual(result.status, 0);
  assert.ok(!existsSync(join(work, 'provider-preview.txt')));
  assert.match(readFileSync(join(work, 'helper.log'), 'utf8'), /byte mismatch/);
});
test('unverified provenance cannot publish a preview', () => {
  const data = JSON.parse(input); data.verified = false;
  const { result, work } = invoke('unverified', JSON.stringify(data));
  assert.notEqual(result.status, 0);
  assert.ok(!existsSync(join(work, 'provider-preview.txt')));
  assert.match(readFileSync(join(work, 'helper.log'), 'utf8'), /qualification missing/);
});
async function listen(server) {
  server.listen(0, '127.0.0.1'); await once(server, 'listening'); return server.address().port;
}
function send(port, body) {
  return new Promise((resolveResponse, reject) => {
    const req = http.request({ hostname: '127.0.0.1', port, method: 'POST',
      path: '/v1beta/models/gemini-3.5-flash-lite:generateContent',
      headers: { 'Content-Type': 'application/json', 'x-goog-api-key': 'LOCAL-ONLY-NO-PROVIDER-KEY' } }, res => {
      res.resume(); res.on('end', () => resolveResponse(res.statusCode));
    });
    req.on('error', reject); req.end(JSON.stringify(body));
  });
}
test('unchanged strict relay rejects old/value-changed bytes, accepts native bytes once', async t => {
  let forwarded = 0, reserved = 0;
  const records = [];
  const upstream = http.createServer((req, res) => { forwarded++; req.resume(); res.end('{}'); });
  const stubPort = await listen(upstream);
  const relay = createStatusRelay({ model: 'gemini-3.5-flash-lite', stubPort,
    approvedPromptSha256: sha(oracle), record: item => records.push(item), reserve: () => { reserved++; } });
  const port = await listen(relay);
  t.after(async () => {
    relay.closeAllConnections(); upstream.closeAllConnections();
    await Promise.all([new Promise(r => relay.close(r)), new Promise(r => upstream.close(r))]);
  });
  const body = JSON.parse(readFileSync(join(preview, 'request-envelope.json'), 'utf8'));
  const old = structuredClone(body); old.contents[0].parts[0].text = readFileSync(approved, 'utf8');
  assert.equal(await send(port, old), 400);
  const changed = structuredClone(body);
  changed.contents[0].parts[0].text = changed.contents[0].parts[0].text.replace('"kpi":77.0000', '"kpi":76.0000');
  assert.notEqual(changed.contents[0].parts[0].text, body.contents[0].parts[0].text);
  assert.equal(await send(port, changed), 400);
  const whitespace = structuredClone(body); whitespace.contents[0].parts[0].text += ' ';
  assert.equal(await send(port, whitespace), 400);
  assert.equal(forwarded, 0); assert.equal(reserved, 0);
  assert.equal(await send(port, body), 200);
  assert.equal(await send(port, body), 409);
  assert.equal(forwarded, 1); assert.equal(reserved, 1);
  assert.equal(records.length, 1);
  assert.deepEqual(Object.keys(records[0]).sort(), ['category', 'elapsedMs', 'httpStatus', 'requestId']);
});
