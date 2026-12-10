import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import {once} from 'node:events';
import {readFile} from 'node:fs/promises';
import WebSocket from 'ws';
import {attachSpeech} from './stream.mjs';

test('live speech gateway and recovery', {skip:!process.env.TEST_WAV}, async t => {
  const server = http.createServer();
  const status = async owner => ({payload:Buffer.from(JSON.stringify({plan:'classic',
    until:owner === 'expired' ? 0 : Date.now()/1000 + 120})).toString('base64')});
  const speech = attachSpeech(server, {status}, {...process.env, LLM_BASE_URL:''});
  server.listen(0,'127.0.0.1');
  await once(server,'listening');
  t.after(() => server.close());
  const endpoint = 'ws://127.0.0.1:'+server.address().port+'/v1/speech';
  const connect = token => new WebSocket(endpoint,{headers:{authorization:'Bearer '+token}});
  const exchange = async (ws, value) => {
    const reply = once(ws,'message');
    ws.send(Buffer.isBuffer(value) ? value : JSON.stringify(value));
    return JSON.parse((await reply)[0]);
  };
  const start = {type:'start',version:1,language:'en',context:{style:'Light cleanup'}};
  async function begin() {
    const {ticket} = await speech.ticket('test');
    const ws = connect(ticket);
    await once(ws,'open');
    t.after(() => ws.terminate());
    assert.equal((await exchange(ws,start)).type,'ready');
    return {ws,ticket};
  }
  await assert.rejects(speech.ticket('expired'), /Subscription/);
  const {ws,ticket} = await begin();
  await once(connect(ticket),'error');
  const wav = await readFile(process.env.TEST_WAV);
  const index = wav.indexOf('data');
  assert.ok(index > 0);
  const pcm = wav.subarray(index+8,index+8+wav.readUInt32LE(index+4));
  let sequence = 0, partial;
  const began = performance.now();
  for (let offset=0; offset<pcm.length; offset+=16000) {
    const frame=Buffer.alloc(4);
    frame.writeUInt32BE(++sequence);
    const ack = await exchange(ws,Buffer.concat([frame,pcm.subarray(offset,offset+16000)]));
    assert.equal(ack.through,sequence);
    if (!partial && ack.partial) {
      partial=ack.partial;
      t.diagnostic('first partial after '+Math.round(performance.now()-began)+' ms (unpaced loopback fixture)');
    }
  }
  assert.ok(partial);
  const closed = once(ws,'close');
  const final = await exchange(ws,{type:'finish',lastSequence:sequence});
  assert.equal(final.type,'final');
  assert.match(final.raw,/project notes/i);
  assert.equal(final.formatted,final.raw);
  assert.match(final.warning,/Refinement unavailable/);
  assert.equal((await closed)[0],1000);

  const broken = await begin();
  const invalid = Buffer.alloc(6); invalid.writeUInt32BE(2);
  assert.equal((await exchange(broken.ws,invalid)).type,'error');
  const cancelled = await begin();
  const disconnected = once(cancelled.ws,'close');
  cancelled.ws.close(1000);
  await disconnected;
  const retry = await begin();
  retry.ws.close();
});
