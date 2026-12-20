import test from 'node:test';
import assert from 'node:assert/strict';
import { once } from 'node:events';
import { createGateway } from './gateway.mjs';

test('rejects weak pairing config', () => assert.throws(() => createGateway({ SKILLTYPE_PAIRING_TOKEN: '1234' })));
test('paired gateway: 3 adapters, no unauthenticated upstream, rate limit, no leaked errors', async () => {
  const token = '00'.repeat(32);
  let now = 0, bad = false;
  const calls = [];
  const env = { SKILLTYPE_PAIRING_TOKEN: token, OPENAI_API_KEY:'o-test', OPENAI_MODEL:'o-model',
    ANTHROPIC_API_KEY:'a-test', ANTHROPIC_MODEL:'a-model', GEMINI_API_KEY:'g-test', GEMINI_MODEL:'g-model' };
  const svc = createGateway(env, async (url, init) => {
    calls.push({ url, init });
    if (bad) return new Response('private upstream details', { status: 401 });
    if (url.includes('openai')) return Response.json({ output: [{type:'message', content:[{type:'output_text',text:'OpenAI reply'}]}] });
    if (url.includes('anthropic')) return Response.json({ content: [{ type:'text', text:'Claude reply' }] });
    return Response.json({candidates:[{content:{parts:[{thought:true,text:'hidden'},{text:'Gemini reply'}]}}]});
  }, () => now);
  svc.listen(0, '127.0.0.1');
  await once(svc,'listening');
  try {
    const base = 'http://127.0.0.1:' + svc.address().port;
    const health = await fetch(base + '/healthz');
    assert.deepEqual(await health.json(), { ok: true });
    assert.equal(calls.length, 0);
    const send = (data, valid = true) => fetch(base + '/v1/ai/generate', { method:'POST',
      headers:{'content-type':'application/json',authorization:'Bearer '+(valid ? token : 'wrong')},
      body:JSON.stringify(data) });
    assert.equal((await send({provider:'openai',text:'sample'},false)).status,401);
    assert.equal((await send({provider:'__proto__',text:'sample'})).status,400);
    assert.equal((await send({provider:'openai',text:'x'.repeat(1201)})).status,400);
    assert.equal(calls.length,0);
    for (const [provider, expected] of [['openai','OpenAI reply'],['claude','Claude reply'],['gemini','Gemini reply']]) {
      const res = await send({provider,text:'sample'});
      assert.equal(res.status,200);
      assert.deepEqual(await res.json(),{text:expected});
    }
    const [o,a,g] = calls;
    assert.equal(o.url,'https://api.openai.com/v1/responses');
    assert.equal(o.init.headers.authorization,'Bearer o-test');
    assert.equal(JSON.parse(o.init.body).store,false);
    assert.equal(a.init.headers['x-api-key'],'a-test');
    assert.equal(g.init.headers['x-goog-api-key'],'g-test');
    assert.match(g.url,/\/g-model:generateContent$/);
    assert.ok(calls.every(x=>x.init.redirect==='error' && JSON.stringify(x.init.body).includes('sample')));
    bad = true;
    const fail = await send({provider:'claude',text:'sample'});
    assert.equal(fail.status,502);
    assert.deepEqual(await fail.json(),{error:'provider_auth_failed'});
    bad = false;
    delete env.GEMINI_MODEL;
    const missing = await send({provider:'gemini',text:'sample'});
    assert.equal(missing.status,503);
    assert.equal(calls.length,4);
    for(let i=0;i<8;i++) assert.equal((await send({provider:'claude',text:'sample'})).status,200);
    assert.equal((await send({provider:'claude',text:'sample'})).status,429);
    now = 3_600_000;
    assert.equal((await send({provider:'claude',text:'sample'})).status,200);
  } finally { await new Promise(resolve=>svc.close(resolve)); }
});
