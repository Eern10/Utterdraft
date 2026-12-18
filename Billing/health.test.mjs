import {test} from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync} from 'node:crypto';
import {mkdtemp,writeFile,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {spawn} from 'node:child_process';
import {once} from 'node:events';
import {capabilities} from './health.mjs';

test('inspection reports metadata only', async()=>{
  assert.deepEqual(await capabilities('test',{}),{protocol_version:1,mode:'test',billing_configured:true,speech_configured:false,writing_configured:false});
  assert.equal((await capabilities('test',{WHISPER_CLI:process.execPath,WHISPER_MODEL:process.execPath})).speech_configured,true);
  assert.equal((await capabilities('test',{LLM_BASE_URL:'https://user:secret@example.invalid',LLM_MODEL:'fixture'})).writing_configured,false);
});

test('actual gateway liveness, auth and webhook validation on loopback', async()=>{
  const d=await mkdtemp(join(tmpdir(),'skilltype-health-'));
  const key=join(d,'signing.pem');
  await writeFile(key,generateKeyPairSync('ed25519').privateKey.export({type:'pkcs8',format:'pem'}),{mode:0o600});
  const child=spawn(process.execPath,[new URL('./server.mjs',import.meta.url).pathname],{env:{
    PATH:process.env.PATH,HOST:'127.0.0.1',PORT:'0',BILLING_MODE:'test',
    BILLING_DATA_DIR:d,SIGNING_KEY_FILE:key,RAZORPAY_KEY_ID:'rzp_test_fixture',
    RAZORPAY_KEY_SECRET:'unused-fixture',RAZORPAY_WEBHOOK_SECRET:'unused-fixture',PLAN_BASIC:'fixture-a',PLAN_CLASSIC:'fixture-b',PLAN_STANDARD:'fixture-c'
  },stdio:['ignore','pipe','inherit']});
  try {
    const listening=(async()=>{for await (const line of child.stdout) {const m=/port (\d+)/.exec(String(line));if(m) return Number(m[1]);}throw Error('Gateway exited');})();
    let timeout;
    const port=await Promise.race([listening,new Promise((_,reject)=>{timeout=setTimeout(()=>reject(Error('startup timeout')),6000)})]).finally(()=>clearTimeout(timeout));
    const url='http://127.0.0.1:'+port;
    const r=await fetch(url+'/healthz');
    assert.equal(r.status,200);
    assert.equal(r.headers.get('cache-control'),'no-store');
    assert.deepEqual(await r.json(),await capabilities('test',{}));
    assert.equal((await fetch(url+'/status',{method:'POST',body:'{}'})).status,401);
    assert.equal((await fetch(url+'/webhook',{method:'POST',body:'{}'})).status,403);
  } finally {
    if(child.exitCode===null && child.signalCode===null){child.kill();await once(child,'exit');}
    await rm(d,{recursive:true,force:true});
  }
});
