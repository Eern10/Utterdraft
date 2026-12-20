import { createHash, timingSafeEqual } from 'node:crypto';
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

const reply = (status, data) => Response.json(data, {status, headers: {
  'cache-control': 'no-store', 'x-content-type-options': 'nosniff'
}});
async function readJSON(stream, max) {
  if (!stream) throw new Error('missing_body');
  const reader = stream.getReader();
  const bytes = new Uint8Array(max);
  let size = 0;
  try {
    for (;;) {
      const {done, value} = await reader.read();
      if (done) break;
      if (size + value.length > max) {
        void reader.cancel().catch(() => {});
        throw new RangeError('body_limit');
      }
      bytes.set(value, size); size += value.length;
    }
  } finally {
    reader.releaseLock();
  }
  return JSON.parse(new TextDecoder('utf-8', {fatal:true}).decode(bytes.subarray(0,size)));
}
export class PilotQuota {
  constructor(ctx) {
    this.storage = ctx.storage;
    this.storage.sql.exec('CREATE TABLE IF NOT EXISTS quota (id INTEGER PRIMARY KEY, window INTEGER NOT NULL, count INTEGER NOT NULL)');
  }
  fetch() {
    const window = Math.floor(Date.now() / 3600000);
    const count = this.storage.transactionSync(() => {
      const sql = this.storage.sql;
      const current = sql.exec('SELECT window, count FROM quota WHERE id = 1').toArray()[0];
      if (current?.window === window && current.count >= 12) return null;
      const next = current?.window === window ? current.count + 1 : 1;
      sql.exec('INSERT OR REPLACE INTO quota VALUES (1, ?, ?)', window, next);
      return next;
    });
    return new Response(null, {status: count === null ? 429 : 204});
  }
}
export async function handle(req, env, fetcher = fetch) {
  const url = new URL(req.url);
  if (req.method === 'GET' && url.pathname === '/healthz' && !url.search) return reply(200, {ok:true});
  if (req.method !== 'POST' || url.pathname !== '/v1/ai/generate' || url.search) return reply(404, {error:'not_found'});
  const token = env.SKILLTYPE_PAIRING_TOKEN;
  if (!token || !/^[0-9a-f]{64}$/i.test(token)) return reply(503, {error:'pilot_not_configured'});
  if (!timingSafeEqual(digest(req.headers.get('authorization') ?? ''), digest('Bearer ' + token)))
    return reply(401, {error:'invalid_pairing_code'});
  if (!/^application\/json(?:;|$)/i.test(req.headers.get('content-type') ?? ''))
    return reply(415, {error:'expected_json'});
  if (Number(req.headers.get('content-length')) > 8192) return reply(413, {error:'request_too_large'});
  let payload;
  try { payload = await readJSON(req.body, 8192); }
  catch(e) { return e instanceof RangeError ? reply(413,{error:'request_too_large'}) : reply(400,{error:'invalid_request'}); }
  const id = payload?.provider;
  const text = typeof payload?.text === 'string' ? payload.text.trim() : '';
  if (typeof id !== 'string' || !Object.hasOwn(providers, id) || !text || text.length > 1200)
    return reply(400, {error:'select_provider_and_enter_text'});
  const adapter = providers[id], key = env[adapter.key], model = env[adapter.model];
  if (!key || !model || !/^[A-Za-z0-9._-]{1,100}$/.test(model))
    return reply(503, {error:'provider_not_configured'});
  try {
    const quota = await env.PILOT_QUOTA.get(env.PILOT_QUOTA.idFromName('pilot')).fetch('https://quota.internal/');
    if (quota.status === 429) return reply(429, {error:'pilot_limit_reached'});
    if (quota.status !== 204) throw new Error('quota_unavailable');
  } catch { return reply(503, {error:'pilot_unavailable'}); }
  try {
    const result = await fetcher(typeof adapter.endpoint === 'function' ? adapter.endpoint(model) : adapter.endpoint, {
      method:'POST', redirect:'error', signal:AbortSignal.timeout(18000),
      headers:{'content-type':'application/json', ...adapter.headers(key)},
      body:JSON.stringify(adapter.body(model,text))
    });
    if (!result.ok) {
      void result.body?.cancel().catch(() => {});
      return reply(502, {error:[401,403].includes(result.status) ? 'provider_auth_failed' :
        result.status === 429 ? 'provider_quota' : 'provider_unavailable'});
    }
    const answer = adapter.answer(await readJSON(result.body,131072));
    if (!answer?.trim()) return reply(502, {error:'provider_returned_no_text'});
    return reply(200, {text:answer.trim().slice(0,6000)});
  } catch { return reply(502, {error:'provider_unavailable'}); }
}
export default { fetch: (req, env) => handle(req, env) };
