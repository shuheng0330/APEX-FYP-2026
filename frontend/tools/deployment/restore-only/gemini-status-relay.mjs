import http from 'node:http';
import https from 'node:https';
import { randomUUID, createHash } from 'node:crypto';
import { appendFileSync, writeFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const MAX_REQUEST = 128 * 1024;
const MAX_RESPONSE = 8 * 1024 * 1024;

export function statusCategory(status) {
  if (status >= 200 && status < 300) return 'HTTP_SUCCESS';
  if (status === 400) return 'REQUEST_REJECTED';
  if (status === 401 || status === 403) return 'AUTH_OR_PERMISSION';
  if (status === 404) return 'ENDPOINT_OR_MODEL_NOT_FOUND';
  if (status === 429) return 'RATE_OR_QUOTA_LIMIT';
  if (status >= 500) return 'UPSTREAM_SERVER_ERROR';
  if (status >= 300 && status < 400) return 'REDIRECT_NOT_FOLLOWED';
  return 'OTHER_HTTP_ERROR';
}

// The stub mode can only connect to numeric IPv4 loopback. Live mode has one fixed TLS upstream.
export function createStatusRelay({ model, stubPort, live = false, record = () => {},
  reserve = () => {}, stubTimeoutMs = 60000, approvedPromptSha256 } = {}) {
  if (!/^[A-Za-z0-9._-]{1,100}$/.test(model ?? '')) throw new Error('Invalid model');
  if (live === true && stubPort !== undefined) throw new Error('Conflicting modes');
  if (approvedPromptSha256 && !/^[a-f0-9]{64}$/i.test(approvedPromptSha256)) throw new Error('Invalid prompt hash');
  if (live && !approvedPromptSha256) throw new Error('Approved prompt hash required');
  if (!live && (!Number.isInteger(stubPort) || stubPort < 1 || stubPort > 65535)) {
    throw new Error('Loopback stub port required');
  }
  const path = `/v1beta/models/${model}:generateContent`;
  let claimed = false;
  const server = http.createServer((req, res) => {
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('Content-Type', 'application/json');
    const reject = (status) => { req.resume(); res.writeHead(status); res.end('{}'); };
    if (req.socket.remoteAddress !== '127.0.0.1') return reject(403);
    if (req.method !== 'POST' || req.url !== path) return reject(404);
    if (claimed) return reject(409);
    if (typeof req.headers['x-goog-api-key'] !== 'string' ||
        !req.headers['content-type']?.startsWith('application/json')) return reject(400);
    const chunks = [];
    let size = 0;
    let rejected = false;
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > MAX_REQUEST) {
        chunks.length = 0;
        if (!rejected) { rejected = true; reject(413); }
      } else if (!rejected) chunks.push(chunk);
    });
    req.on('error', () => { rejected = true; });
    req.on('end', () => {
      if (rejected || res.destroyed) return;
      const body = Buffer.concat(chunks);
      if (approvedPromptSha256) {
        try {
          const parsed = JSON.parse(body.toString('utf8'));
          const content = parsed.contents?.[0];
          const parts = content?.parts;
          const config = parsed.generationConfig;
          if (Object.keys(parsed).sort().join(',') !== 'contents,generationConfig' ||
              parsed.contents.length !== 1 || Object.keys(content).join(',') !== 'parts' ||
              parts.length !== 1 || Object.keys(parts[0]).join(',') !== 'text' ||
              typeof parts[0].text !== 'string' || config?.temperature !== 0.2 ||
              config?.maxOutputTokens !== 4096 || config?.responseMimeType !== 'application/json' ||
              Object.keys(config).sort().join(',') !== 'maxOutputTokens,responseMimeType,responseSchema,temperature' ||
              createHash('sha256').update(parts[0].text, 'utf8').digest('hex') !== approvedPromptSha256.toLowerCase()) {
            return reject(400);
          }
        } catch { return reject(400); }
      }
      // Recheck after reading: two concurrent incoming requests must never both dispatch.
      if (claimed) return reject(409);
      claimed = true;
      try { reserve(); } catch { return reject(409); }
      const requestId = randomUUID();
      const started = Date.now();
      const transport = live ? https : http;
      let done = false;
      let upstreamStatus = null;
      let retryAfter;
      let timer;
      const finish = (category, responseStatus, body = Buffer.from('{}')) => {
        if (done) return;
        done = true;
        clearTimeout(timer);
        // No headers, payloads, provider bodies, error messages, names or credentials are logged.
        try { record({ requestId, httpStatus: upstreamStatus, category, elapsedMs: Date.now() - started }); }
        catch { responseStatus = 502; body = Buffer.from('{}'); }
        if (!res.destroyed) {
          if (retryAfter) res.setHeader('Retry-After', retryAfter);
          res.writeHead(responseStatus); res.end(body);
        }
      };
      const upstream = transport.request({
        hostname: live ? 'generativelanguage.googleapis.com' : '127.0.0.1',
        port: live ? 443 : stubPort,
        method: 'POST', path,
        headers: { 'Content-Type': 'application/json', 'x-goog-api-key': req.headers['x-goog-api-key'] },
        // Normal Node HTTPS certificate and hostname verification remain enabled.
        ...(live ? { rejectUnauthorized: true } : {}),
        agent: false,
      }, (response) => {
        upstreamStatus = response.statusCode;
        const hint = response.headers['retry-after'];
        if (typeof hint === 'string' && hint.length <= 100 && /^[\x20-\x7e]+$/.test(hint)) retryAfter = hint.trim();
        const received = [];
        let bytes = 0;
        response.on('data', (chunk) => {
          bytes += chunk.length;
          if (bytes > MAX_RESPONSE) {
            finish('RESPONSE_TOO_LARGE', 502);
            response.destroy(); upstream.destroy();
          } else if (!done) received.push(chunk);
        });
        response.on('end', () => finish(statusCategory(upstreamStatus), upstreamStatus, Buffer.concat(received)));
        response.on('error', () => finish('TRANSPORT_FAILURE', 502));
      });
      timer = setTimeout(() => {
        finish('UPSTREAM_TIMEOUT', 504);
        upstream.destroy();
      }, live ? 60000 : stubTimeoutMs);
      upstream.on('error', () => finish('TRANSPORT_FAILURE', 502));
      res.on('close', () => {
        if (!done) { finish('CLIENT_DISCONNECTED', 502); upstream.destroy(); }
      });
      upstream.end(body);
    });
  });
  server.requestTimeout = 65000;
  server.headersTimeout = 10000;
  return server;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  try {
    const args = process.argv.slice(2);
    const get = (name) => args[args.indexOf(name) + 1];
    if (!args.includes('--approve-one-live-request') ||
        !['--model', '--port', '--status-log', '--reservation', '--prompt-sha256'].every((name) => args.includes(name))) {
      throw new Error('Explicit activation required');
    }
    const port = Number(get('--port'));
    if (!Number.isInteger(port) || port < 1024 || port > 65535) throw new Error('Invalid port');
    const relay = createStatusRelay({ model: get('--model'), live: true, approvedPromptSha256: get('--prompt-sha256'),
      reserve: () => writeFileSync(get('--reservation'), 'reserved-before-forward\n', { flag: 'wx', mode: 0o600 }),
      record: (entry) => appendFileSync(get('--status-log'), JSON.stringify(entry) + '\n', { mode: 0o600 }),
    });
    relay.on('error', () => { process.stderr.write('Relay could not start.\n'); process.exitCode = 1; });
    relay.listen(port, '127.0.0.1', () => process.stdout.write('Single-request loopback relay ready. No request sent.\n'));
  } catch {
    process.stderr.write('Relay refused activation. Review the approved configuration and arguments.\n');
    process.exitCode = 1;
  }
}
