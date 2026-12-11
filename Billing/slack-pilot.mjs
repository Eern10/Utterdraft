import {randomBytes, timingSafeEqual} from 'node:crypto';
import {BillingError} from './service.mjs';

const root = 'https://slack.com';
const scope = 'channels:history';
const exactHash = /^[a-f0-9]{64}$/;
function same(a,b) {
  return typeof a === 'string' && typeof b === 'string' &&
    Buffer.byteLength(a) === Buffer.byteLength(b) && timingSafeEqual(Buffer.from(a), Buffer.from(b));
}

export function createSlackPilot(env, request = fetch, now = Date.now) {
  if (env.SLACK_PILOT_ENABLED !== '1') return null;
  if (env.BILLING_MODE !== 'test') throw Error('Slack pilot requires a test gateway.');
  const clientID = env.SLACK_CLIENT_ID, secret = env.SLACK_CLIENT_SECRET;
  const owner = env.SLACK_PILOT_OWNER_SHA256, team = env.SLACK_PILOT_TEAM, channel = env.SLACK_PILOT_CHANNEL;
  const redirect = new URL(env.SLACK_REDIRECT_URI);
  if (!clientID || !secret || !exactHash.test(owner || '') || !/^T[A-Z0-9]{8,}$/.test(team || '') ||
      !/^C[A-Z0-9]{8,}$/.test(channel || '') || redirect.protocol !== 'https:' ||
      redirect.pathname !== '/v1/connectors/slack/callback' || redirect.username || redirect.password ||
      redirect.search || redirect.hash) throw Error('Invalid Slack pilot configuration.');
  let pending, token, verified = false, generation = 0;
  function check(account) {
    if (!same(account,owner)) throw new BillingError('Slack pilot is not enabled for this account.',403);
  }
  async function call(method, fields, authorization) {
    const response = await request(root + '/api/' + method, {
      method: 'POST', redirect: 'error', signal: AbortSignal.timeout(10000),
      headers: {'content-type':'application/x-www-form-urlencoded', ...(authorization ? {authorization} : {})},
      body: new URLSearchParams(fields)
    });
    if (!response.ok) throw new BillingError('Slack did not respond to the test.',502);
    const data = await response.json();
    if (!data.ok) throw new BillingError('Slack refused the request. Confirm the bot is in the test channel.',502);
    return data;
  }
  function start(account) {
    check(account);
    const state = randomBytes(32).toString('hex');
    generation++;
    pending = {state, expires:now()+300000, generation};
    const authorize = new URL(root + '/oauth/v2/authorize');
    authorize.search = new URLSearchParams({client_id:clientID, redirect_uri:redirect.href, scope, state, team});
    return {authorizeURL:authorize.href};
  }
  async function callback(params) {
    const attempt = pending;
    if (!attempt || now() >= attempt.expires || !same(params.get('state'),attempt.state)) {
      throw new BillingError('Invalid or expired Slack connection request.',400);
    }
    pending = undefined;
    const code = params.get('code');
    if (!code || code.length > 2048 || params.has('error')) throw new BillingError('Slack connection was not approved.',400);
    const data = await call('oauth.v2.access',{client_id:clientID, client_secret:secret, redirect_uri:redirect.href, code});
    if (generation !== attempt.generation || data.team?.id !== team || data.is_enterprise_install ||
        data.token_type !== 'bot' || data.scope !== scope || typeof data.access_token !== 'string' ||
        !/^xoxb-[\w-]+$/.test(data.access_token)) throw new BillingError('Slack returned an unexpected account or permission.',403);
    token = data.access_token; verified = false;
    return {message:'Slack authorization received. Return to SkillType and run Test Slack access.'};
  }
  async function test(account) {
    check(account);
    const current = token, revision = generation;
    verified = false;
    if (!current) throw new BillingError('Connect Slack before testing.',409);
    const data = await call('conversations.history',{channel,limit:'1'},'Bearer '+current);
    if (current !== token || generation !== revision || !Array.isArray(data.messages)) throw new BillingError('Could not verify Slack access.',409);
    verified = true;
    return {state:'verified',sampleAvailable:data.messages.length > 0};
  }
  return {
    start, callback, test,
    status(account) {check(account);return {state:verified?'verified':token?'authorized':'not-connected'};},
    disconnect(account) {check(account);generation++;pending=undefined;token=undefined;verified=false;return {state:'not-connected'};}
  };
}
