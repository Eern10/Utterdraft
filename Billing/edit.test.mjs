import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import {once} from 'node:events';
import {editSelection} from './edit.mjs';
test('edit validates action, checks subscription and returns only a proposal',async()=>{
  const input={operation:'Translate',source:'Friday',language:'Spanish'};
  const service=until=>({status:async()=>({payload:Buffer.from(JSON.stringify({until})).toString('base64')})});
  await assert.rejects(editSelection(service(0),'owner',input),e=>e.status===403);
  await assert.rejects(editSelection(service(Infinity),'owner',{...input,operation:'Run tool'}),e=>e.status===422);
  const server=http.createServer(async(req,res)=>{
    const bytes=[];for await(const c of req)bytes.push(c);
    const request=JSON.parse(Buffer.concat(bytes));
    assert.equal(JSON.parse(request.messages[1].content).targetLanguage,'Spanish');
    res.end(JSON.stringify({message:{content:'viernes'}}));
  });
  server.listen(0,'127.0.0.1');await once(server,'listening');
  try {assert.deepEqual(await editSelection(service(Date.now()/1000+60),'owner',input,
    {LLM_BASE_URL:'http://127.0.0.1:'+server.address().port,LLM_MODEL:'test'}),{proposedText:'viernes'});}
  finally {server.close();}
});
