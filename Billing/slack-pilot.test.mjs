import test from 'node:test';
import assert from 'node:assert/strict';
import {createSlackPilot} from './slack-pilot.mjs';
const owner='a'.repeat(64);
const env={SLACK_PILOT_ENABLED:'1',BILLING_MODE:'test',SLACK_CLIENT_ID:'123.45',SLACK_CLIENT_SECRET:'fixture',
  SLACK_PILOT_OWNER_SHA256:owner,SLACK_PILOT_TEAM:'T123456789',SLACK_PILOT_CHANNEL:'C123456789',
  SLACK_REDIRECT_URI:'https://example.test/v1/connectors/slack/callback'};
const authorized={ok:true,team:{id:env.SLACK_PILOT_TEAM},token_type:'bot',scope:'channels:history',access_token:'xoxb-fixture'};
const reply=o=>({ok:true,json:async()=>o});
const state=p=>new URL(p.start(owner).authorizeURL).searchParams.get('state');
const cb=(s)=>new URLSearchParams({state:s,code:'fixture-code'});
test('disabled by default and refuses live billing',()=>{
  assert.equal(createSlackPilot({}),null);
  assert.throws(()=>createSlackPilot({...env,BILLING_MODE:'live'}),/test gateway/);
});
test('owner gate and single-use expiring callback',async()=>{
  let at=0; let calls=0;
  const p=createSlackPilot(env,async()=>{calls++;return reply(authorized)},()=>at);
  assert.throws(()=>p.start('b'.repeat(64)),/not enabled/);
  const gone=state(p);at=300001;
  await assert.rejects(p.callback(cb(gone)),/expired/);
  const valid=state(p);
  await assert.rejects(p.callback(cb('f'.repeat(64))),/Invalid/);
  await p.callback(cb(valid));
  await assert.rejects(p.callback(cb(valid)),/expired/);
  assert.equal(calls,1);
});
test('wrong team or additional scopes cannot connect',async()=>{
  for (const bad of [{team:{id:'TOTHER123'}},{scope:'channels:history,chat:write'}]) {
    const p=createSlackPilot(env,async()=>reply({...authorized,...bad}));
    await assert.rejects(p.callback(cb(state(p))),/unexpected/);
    assert.equal(p.status(owner).state,'not-connected');
  }
});
test('uses only the fixed channel and returns no text or token',async()=>{
  const p=createSlackPilot(env,async(url,options)=>{
    if(url.endsWith('oauth.v2.access')) return reply(authorized);
    assert.equal(url,'https://slack.com/api/conversations.history');
    assert.equal(options.body.get('channel'),env.SLACK_PILOT_CHANNEL);
    assert.equal(options.body.get('limit'),'1');
    return reply({ok:true,messages:[{text:'private-fixture'}]});
  });
  await p.callback(cb(state(p)));
  assert.deepEqual(p.status(owner),{state:'authorized'});
  assert.deepEqual(await p.test(owner),{state:'verified',sampleAvailable:true});
  assert.deepEqual(p.disconnect(owner),{state:'not-connected'});
  await assert.rejects(p.test(owner),/Connect Slack/);
});
