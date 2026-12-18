import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash, randomBytes} from 'node:crypto';
import {once} from 'node:events';
import {createSlackGateway} from './slack-gateway.mjs';

const key = randomBytes(32).toString('hex');
const team = 'T012345678', channel = 'C012345678';
const prefix = '/v1/connectors/slack/';
const env = {
  SLACK_PILOT_ENABLED: '1',
  SLACK_CLIENT_ID: 'fixture.client',
  SLACK_CLIENT_SECRET: 'fixture-only',
  SLACK_REDIRECT_URI: 'https://pilot.example.test' + prefix + 'callback',
  SLACK_PILOT_TEAM: team,
  SLACK_PILOT_CHANNEL: channel,
  SLACK_PILOT_OWNER_SHA256: createHash('sha256').update(key).digest('hex')
};

async function setup(t, overrides = {}, now = Date.now) {
  const calls = [];
  const request = async (url, options) => {
    calls.push(url);
    if (url.endsWith('/oauth.v2.access')) {
      return Response.json({ok: true, team: {id: team}, token_type: 'bot', scope: 'channels:history',
        access_token: 'xoxb-fixture', ...overrides});
    }
    assert.equal(url, 'https://slack.com/api/conversations.history');
    assert.equal(options.headers.authorization, 'Bearer xoxb-fixture');
    assert.equal(options.body.get('channel'), channel);
    assert.equal(options.body.get('limit'), '1');
    return Response.json({ok: true, messages: [{text: 'Fixture message must not reach the client.'}]});
  };
  const server = createSlackGateway(env, {request, now});
  server.listen(0, '127.0.0.1');
  await once(server, 'listening');
  t.after(() => new Promise(resolve => server.close(resolve)));
  const base = 'http://127.0.0.1:' + server.address().port;
  const post = (action, credential = key, body = '{}') => fetch(base + prefix + action, {
    method: 'POST', headers: credential ? {authorization: 'Bearer ' + credential} : {}, body
  });
  const begin = async () => {
    const response = await post('start');
    assert.equal(response.status, 200);
    const url = new URL((await response.json()).authorizeURL);
    assert.equal(url.hostname, 'slack.com');
    assert.equal(url.searchParams.get('scope'), 'channels:history');
    assert.equal(url.searchParams.get('team'), team);
    return url.searchParams.get('state');
  };
  const callback = (state, extra = '') => fetch(base + prefix + 'callback?code=fixture&state=' + state + extra);
  return {base, calls, post, begin, callback};
}

test('fails closed without opt-in and in live billing mode', () => {
  assert.throws(() => createSlackGateway({...env, SLACK_PILOT_ENABLED: '0'}), /opt-in/);
  assert.throws(() => createSlackGateway({...env, BILLING_MODE: 'live'}), /test service/);
});

test('serves only authorized Slack routes, without billing or cloud endpoints', async t => {
  const {base, post, calls} = await setup(t);
  assert.equal((await post('start', null)).status, 401);
  assert.equal((await post('start', '1'.repeat(64))).status, 403);
  assert.equal((await post('start', key, 'x'.repeat(1025))).status, 413);
  for (const path of ['/checkout', '/dictate', '/status', prefix + 'constructor']) {
    assert.equal((await fetch(base + path, {method: 'POST'})).status, 404);
  }
  assert.deepEqual(calls, []);
});

test('authorizes, verifies one channel without exposing content, and disconnects', async t => {
  const {calls, post, begin, callback} = await setup(t);
  assert.equal((await post('test')).status, 409);
  const state = await begin();
  assert.equal((await callback('0'.repeat(64))).status, 400);
  assert.equal((await callback(state, '&state=' + state)).status, 400);
  assert.deepEqual(calls, []);
  const authorized = await callback(state);
  assert.equal(authorized.status, 200);
  assert.equal(authorized.headers.get('cache-control'), 'no-store');
  assert.equal((await callback(state)).status, 400);
  assert.deepEqual(await (await post('status')).json(), {state: 'authorized'});
  const result = await post('test', key, '{"channel":"another"}');
  assert.equal(result.status, 200);
  assert.deepEqual(await result.json(), {state: 'verified', sampleAvailable: true});
  assert.deepEqual(await (await post('status')).json(), {state: 'verified'});
  assert.deepEqual(await (await post('disconnect')).json(), {state: 'not-connected'});
  assert.equal((await post('test')).status, 409);
  assert.equal(calls.length, 2);
});

test('rejects the wrong workspace, extra scope, and expiration', async t => {
  for (const overrides of [{team: {id: 'T999999999'}}, {scope: 'channels:history,chat:write'}]) {
    const {begin, callback, post} = await setup(t, overrides);
    assert.equal((await callback(await begin())).status, 403);
    assert.deepEqual(await (await post('status')).json(), {state: 'not-connected'});
  }
  let instant = 0;
  const {begin, callback, calls} = await setup(t, {}, () => instant);
  const state = await begin();
  instant += 300_000;
  assert.equal((await callback(state)).status, 400);
  assert.deepEqual(calls, []);
});
