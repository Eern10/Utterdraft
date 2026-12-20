import { createServer } from 'node:http';
import { timingSafeEqual, createHash } from 'node:crypto';
import { pathToFileURL } from 'node:url';

const providers = {
  openai: { key: 'OPENAI_API_KEY', model: 'OPENAI_MODEL', endpoint: 'https://api.openai.com/v1/responses',
    headers: key => ({ authorization: 'Bearer ' + key }),
    body: (model, text) => ({ model, input: text, max_output_tokens: 256, store: false }),
    answer: d => d.output?.flatMap(item => item.type === 'message' ? (item.content ?? []) : [])
      .filter(part => part.type === 'output_text').map(part => part.text).join('\n') },
  claude: { key: 'ANTHROPIC_API_KEY', model: 'ANTHROPIC_MODEL', endpoint: 'https://api.anthropic.com/v1/messages',
    headers: key => ({ 'x-api-key': key, 'anthropic-version': '2023-06-01' }),
    body: (model, text) => ({ model, max_tokens: 256, messages: [{ role: 'user', content: text }] }),
    answer: d => d.content?.filter(part => part.type === 'text').map(part => part.text).join('\n') },
  gemini: { key: 'GEMINI_API_KEY', model: 'GEMINI_MODEL',
    endpoint: model => 'https://generativelanguage.googleapis.com/v1beta/models/' + model + ':generateContent',
    headers: key => ({ 'x-goog-api-key': key }),
    body: (_model, text) => ({ contents: [{ parts: [{ text }] }], generationConfig: { maxOutputTokens: 256 } }),
    answer: d => d.candidates?.[0]?.content?.parts?.filter(p => !p.thought && typeof p.text === 'string').map(p => p.text).join('\n') }
};
const digest = x => createHash('sha256').update(x).digest();
const reply = (res, code, data) => {
  res.writeHead(code, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', 'x-content-type-options': 'nosniff' });
  res.end(JSON.stringify(data));
};
async function readJSON(input, max) {
  const chunks = []; let size = 0;
  for await (const part of input) {
    size += part.length;
    if (size > max) throw new Error('too_large');
    chunks.push(Buffer.from(part));
  }
  return JSON.parse(Buffer.concat(chunks).toString('utf8'));
}

export function createGateway(env = process.env, fetcher = fetch, clock = Date.now) {
  const token = env.SKILLTYPE_PAIRING_TOKEN ?? '';
  if (!/^[0-9a-f]{64}$/i.test(token)) throw new Error('Set a securely generated 32-byte hexadecimal SKILLTYPE_PAIRING_TOKEN');
  const expected = digest('Bearer ' + token);
  let allocated = 0, windowStart = clock(), inflight = 0;
  const server = createServer(async (req, res) => {
    if (req.method === 'GET' && req.url === '/healthz') return reply(res, 200, { ok: true });
    const route = '/v1/ai/generate';
    if (req.url !== route || req.method !== 'POST') return reply(res, 404, { error: 'not_found' });
    if (!timingSafeEqual(digest(req.headers.authorization ?? ''), expected)) return reply(res, 401, { error: 'invalid_pairing_code' });
    if (!/^application\/json(?:;|$)/i.test(req.headers['content-type'] ?? '')) return reply(res, 415, { error: 'expected_json' });
    if (Number(req.headers['content-length']) > 8192) return reply(res, 413, { error: 'request_too_large' });
    if (clock() - windowStart >= 60 * 60 * 1000) { windowStart = clock(); allocated = 0; }
    if (allocated >= 12 || inflight >= 2) return reply(res, 429, { error: 'pilot_limit_reached' });
    inflight++;
    try {
      let payload;
      try { payload = await readJSON(req, 8192); }
      catch { if (!res.destroyed) reply(res, 400, { error: 'invalid_request' }); return; }
      const id = payload?.provider, text = typeof payload?.text === 'string' ? payload.text.trim() : '';
      if (typeof id !== 'string' || !Object.hasOwn(providers, id) || !text || text.length > 1200)
        return reply(res, 400, { error: 'select_provider_and_enter_text' });
      const adapter = providers[id], key = env[adapter.key], model = env[adapter.model];
      if (!key || !model || !/^[A-Za-z0-9._-]{1,100}$/.test(model))
        return reply(res, 503, { error: 'provider_not_configured' });
      if (allocated >= 12) return reply(res, 429, { error: 'pilot_limit_reached' });
      allocated++;
      try {
        const result = await fetcher(typeof adapter.endpoint === 'function' ? adapter.endpoint(model) : adapter.endpoint, {
          method: 'POST', redirect: 'error', signal: AbortSignal.timeout(18000),
          headers: { 'content-type': 'application/json', ...adapter.headers(key) },
          body: JSON.stringify(adapter.body(model, text)),
        });
        if (!result.ok) {
          await result.body?.cancel();
          const error = [401,403].includes(result.status) ? 'provider_auth_failed' :
            result.status === 429 ? 'provider_quota' : 'provider_unavailable';
          return reply(res, 502, { error });
        }
        const answer = adapter.answer(await readJSON(result.body, 131072));
        if (!answer?.trim()) return reply(res, 502, { error: 'provider_returned_no_text' });
        return reply(res, 200, { text: answer.trim().slice(0, 6000) });
      } catch {
        return reply(res, 502, { error: 'provider_unavailable' });
      }
    } finally {
      inflight--;
    }
  });
  server.requestTimeout = 15000;
  server.headersTimeout = 10000;
  return server;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  createGateway().listen(Number(process.env.PORT || 8789), process.env.SKILLTYPE_BIND_HOST || '127.0.0.1');
}
