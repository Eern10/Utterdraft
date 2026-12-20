import { test } from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { handle, PilotQuota } from './worker.mjs';
const token = 'a'.repeat(64), url = 'https://skill.example/v1/ai/generate';
let calls = 0;
const db = new DatabaseSync(':memory:');
const storage = {
 sql:{exec(s,...args){ const st=db.prepare(s); return /^SELECT/.test(s) ? {toArray:()=>st.all(...args)} : st.run(...args); }},
 transactionSync(fn){db.exec('BEGIN'); try {const r=fn();db.exec('COMMIT');return r;} catch(e){db.exec('ROLLBACK');throw e;}}
};
const env = {SKILLTYPE_PAIRING_TOKEN:token,GEMINI_API_KEY:'fixture',GEMINI_MODEL:'gemini-fixture',
 PILOT_QUOTA:{idFromName:n=>n,get:()=>new PilotQuota({storage})}};
const request=(body={provider:'gemini',text:'Hello'},auth=token) => new Request(url,{
 method:'POST',headers:{authorization:'Bearer '+auth,'content-type':'application/json'},body:JSON.stringify(body)});
const fetcher=async (u,o)=>{
 calls++; assert.equal(u,'https://generativelanguage.googleapis.com/v1beta/models/gemini-fixture:generateContent');
 assert.equal(o.redirect,'error'); assert.equal(o.headers['x-goog-api-key'],'fixture');
 return Response.json({candidates:[{content:{parts:[{text:'Hello!'}]}}]});
};
test('health, pairing token, allowed provider, bounded body',async()=>{
 assert.deepEqual(await (await handle(new Request('https://skill.example/healthz'),env,fetcher)).json(),{ok:true});
 assert.equal((await handle(request(undefined,'bad'),env,fetcher)).status,401);
 assert.equal((await handle(request(),{},fetcher)).status,503);
 assert.equal((await handle(request({provider:'claude',text:'Hi'}),env,fetcher)).status,503);
 assert.equal((await handle(request({provider:'__proto__',text:'Hi'}),env,fetcher)).status,400);
 assert.equal((await handle(request({provider:'gemini',text:'a'.repeat(1201)}),env,fetcher)).status,400);
 assert.equal((await handle(request({provider:'gemini',text:'a'.repeat(9000)}),env,fetcher)).status,413);
 assert.equal(calls,0);
});
test('quota fails closed and Gemini returns the iPhone response shape',async()=>{
 assert.equal((await handle(request(),{...env,PILOT_QUOTA:undefined},fetcher)).status,503);
 assert.deepEqual(await (await handle(request(),env,fetcher)).json(),{text:'Hello!'});
});
test('quota persists across object recreation and caps concurrent requests',async()=>{
 const replies=await Promise.all(Array.from({length:14},()=>handle(request(),env,fetcher)));
 assert.equal(replies.filter(r=>r.status===200).length,11);
 assert.equal(replies.filter(r=>r.status===429).length,3);
 assert.equal(calls,12);
});
