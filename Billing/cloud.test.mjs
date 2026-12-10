import {dictate} from './cloud.mjs';
import {Readable} from 'node:stream';
import http from 'node:http';
import {readFile} from 'node:fs/promises';
import assert from 'node:assert/strict';
import test from 'node:test';
test('speech route uses actual ASR and passes transcript, vocabulary and tone to writing service',{skip:!process.env.TEST_WAV},async()=>{
 const audio=await readFile(process.env.TEST_WAV);
 const req=Readable.from([audio]);req.headers={'x-skilltype-context':Buffer.from(JSON.stringify({language:'en',context:{style:'Light cleanup',tone:'Professional',app:'Mail'},vocabulary:{sam:'Sam'}})).toString('base64')};
 const entitlement={status:async()=>({payload:Buffer.from(JSON.stringify({plan:'classic',until:Date.now()/1000+100})).toString('base64')})};
 let received;
 const server=http.createServer(async(q,r)=>{const chunks=[];for await(const c of q)chunks.push(c);received=JSON.parse(Buffer.concat(chunks));r.end(JSON.stringify({message:{content:'Writing service fixture.'}}));});
 await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
 try{
 const result=await dictate(req,entitlement,'fixture',{...process.env,LLM_BASE_URL:'http://127.0.0.1:'+server.address().port,LLM_MODEL:'fixture'});
 assert.match(result.raw,/project notes/i);assert.equal(result.formatted,'Writing service fixture.');
 const context=JSON.parse(received.messages[1].content);assert.equal(context.tone,'Professional');assert.equal(context.raw,result.raw);assert.equal(context.app,'Mail');assert.equal(context.vocabulary.sam,'Sam');
 }finally{server.close();}
});
