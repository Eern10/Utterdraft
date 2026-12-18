import {createSlackPilot} from './slack-pilot.mjs';
import {capabilities} from "./health.mjs";
import {editSelection} from './edit.mjs';
import {attachSpeech} from './stream.mjs';
import {dictate} from './cloud.mjs';
import http from 'node:http';
import {readFileSync, mkdirSync} from 'node:fs';
import {join} from 'node:path';
import {createPrivateKey} from 'node:crypto';
import {Billing, BillingError, prices, customer, validMac, cycles} from './service.mjs';

const env = process.env;
function required(key) { if (!env[key]) throw Error('Missing '+key); return env[key]; }
const mode = required('BILLING_MODE');
if (!['test','live'].includes(mode)) throw Error('BILLING_MODE must be test or live');
const keyID = required('RAZORPAY_KEY_ID');
if (!keyID.startsWith('rzp_'+mode+'_')) throw Error('Key and billing mode do not match.');
const secret = required('RAZORPAY_KEY_SECRET'), hookSecret = required('RAZORPAY_WEBHOOK_SECRET');
const auth = 'Basic '+Buffer.from(keyID+':'+secret).toString('base64');
const signingKey = createPrivateKey(readFileSync(required('SIGNING_KEY_FILE')));
if (signingKey.asymmetricKeyType !== 'ed25519') throw Error('Use an Ed25519 signing key.');
const planIDs = Object.fromEntries(Object.keys(prices).map(k=>[k,required('PLAN_'+k.toUpperCase())]));
const directory = required('BILLING_DATA_DIR');
process.umask(0o077);
mkdirSync(directory,{recursive:true,mode:0o700});
async function api(method,path,body) {
  const r = await fetch('https://api.razorpay.com/v1'+path,{method,headers:{authorization:auth,'content-type':'application/json'},
                       body: body ? JSON.stringify(body) : undefined,signal:AbortSignal.timeout(15000)});
  if (!r.ok) {
    const e = new BillingError('Razorpay could not complete this request. Check status before retrying.',502);
    e.definitiveRejection = [400,401,403,422].includes(r.status);
    throw e;
  }
  return r.json();
}
const service = new Billing({file:join(directory,mode+'.sqlite'),api,keyID,keySecret:secret,signingKey,planIDs,environment:mode});
const slackPilot = createSlackPilot(env);
const assets = new Map([['/checkout',['checkout.html','text/html']],['/checkout.js',['checkout.js','text/javascript']],['/checkout.css',['checkout.css','text/css']]]);
const server = http.createServer(async(req,res)=>{
  res.setHeader('cache-control','no-store'); res.setHeader('referrer-policy','no-referrer');
  res.setHeader('x-content-type-options','nosniff'); res.setHeader('x-frame-options','DENY');
  const reply = (code,value)=>{res.writeHead(code,{'content-type':'application/json'});res.end(JSON.stringify(value));};
  try {
    const path = req.url.split('?')[0];
    if (req.method === 'GET' && path === '/healthz') return reply(200,await capabilities(mode,env));
    if (req.method === 'GET' && assets.has(path)) {
      const [name,type] = assets.get(path);res.setHeader('content-type',type+'; charset=utf-8');
      res.end(readFileSync(new URL('public/'+name,import.meta.url))); return;
    }
    if (req.method === 'GET' && path === '/v1/connectors/slack/callback' && slackPilot)
      return reply(200,await slackPilot.callback(new URL(req.url,'http://localhost').searchParams));
    if (req.method !== 'POST') throw new BillingError('Not found.',404);
    if(path==='/dictate') return reply(200,await dictate(req,service,customer(req.headers.authorization)));
    const chunks=[]; let size=0;
    for await (const c of req) { size+=c.length; if (size>262144) throw new BillingError('Request too large.',413); chunks.push(c); }
    const raw=Buffer.concat(chunks);
    if (path==='/webhook' && !validMac(raw,req.headers['x-razorpay-signature'],hookSecret))
      throw new BillingError('Invalid webhook.',403);
    let body;
    try { body=JSON.parse(raw.toString() || '{}'); } catch { throw new BillingError('Malformed JSON.'); }
    if (!body || typeof body !== 'object' || Array.isArray(body)) throw new BillingError('Expected an object.');
    if (path==='/webhook') { await service.webhook(body); return reply(200,{}); }
    if (path==='/session') {
      const row=service.session(body.ticket);
      return reply(200,{key:keyID,subscription_id:row.sub,plan:row.plan,rupees:prices[row.plan]/100,mode,cycles});
    }
    if (path==='/confirm') return reply(200,await service.confirm(body));
    const owner=customer(req.headers.authorization);
    if (path.startsWith('/v1/connectors/slack/') && slackPilot) {
      const action = path.slice('/v1/connectors/slack/'.length);
      if (action === 'start') return reply(200,slackPilot.start(owner));
      if (action === 'test') return reply(200,await slackPilot.test(owner));
      if (action === 'status') return reply(200,slackPilot.status(owner));
      if (action === 'disconnect') return reply(200,slackPilot.disconnect(owner));
    }
    if (path==='/v1/edits') return reply(200,await editSelection(service,owner,body));
    if (path==='/v1/speech/tickets') return reply(200,await speech.ticket(owner));
    if (path==='/start') return reply(200,await service.start(owner,body.plan));
    if (path==='/status') return reply(200,await service.status(owner));
    if (path==='/cancel') return reply(200,await service.cancel(owner));
    throw new BillingError('Not found.',404);
  } catch(e) {
    reply(e instanceof BillingError ? e.status : 503,{error:e instanceof BillingError ? e.message : 'Billing is temporarily unavailable. Try again shortly.'});
  }
});
const speech = attachSpeech(server, service);
server.listen(Number(env.PORT || 8787),env.HOST || "127.0.0.1",()=>console.log("SkillType gateway listening on port "+server.address().port+" ("+mode+")."));
