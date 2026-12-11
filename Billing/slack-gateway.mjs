import {createHash} from 'node:crypto';
import {createServer} from 'node:http';
import {pathToFileURL} from 'node:url';
import {BillingError} from './service.mjs';
import {createSlackPilot} from './slack-pilot.mjs';

const prefix = '/v1/connectors/slack/';
const actions = new Set(['start', 'status', 'test', 'disconnect']);

export function createSlackGateway(env, {request = fetch, now = Date.now} = {}) {
  if (env.SLACK_PILOT_ENABLED !== '1' || (env.BILLING_MODE && env.BILLING_MODE !== 'test')) {
    throw new Error('The standalone Slack gateway is an opt-in test service.');
  }
  const pilot = createSlackPilot({...env, BILLING_MODE: 'test'}, request, now);
  return createServer({requestTimeout: 15_000, headersTimeout: 10_000}, async (req, res) => {
    const reply = (code, value) => {
      res.writeHead(code, {
        'content-type': 'application/json; charset=utf-8',
        'cache-control': 'no-store',
        'referrer-policy': 'no-referrer',
        'x-content-type-options': 'nosniff',
        'x-frame-options': 'DENY',
        'content-security-policy': "default-src 'none'; frame-ancestors 'none'"
      });
      res.end(JSON.stringify(value));
    };
    try {
      const [path, query] = req.url.split(/\?(.*)/s, 2);
      if (req.method === 'GET' && path === prefix + 'callback') {
        const params = new URLSearchParams(query);
        if (['state', 'code', 'error'].some(key => params.getAll(key).length > 1)) {
          return reply(400, {error: 'Invalid Slack connection request.'});
        }
        return reply(200, await pilot.callback(params));
      }
      if (req.method !== 'POST' || query !== undefined || !path.startsWith(prefix)) {
        return reply(404, {error: 'Not found.'});
      }
      const action = path.slice(prefix.length);
      if (!actions.has(action)) return reply(404, {error: 'Not found.'});
      // This independent pilot key is not a Slack credential or a billing recovery key.
      const match = /^Bearer ([a-f0-9]{64})$/.exec(req.headers.authorization ?? '');
      if (!match) return reply(401, {error: 'Slack pilot key required.'});
      const owner = createHash('sha256').update(match[1]).digest('hex');
      pilot.status(owner); // Authenticate before reading even a small request body.
      const size = req.headers['content-length'];
      if (req.headers['transfer-encoding'] || (size !== undefined && (!/^\d+$/.test(size) || Number(size) > 1024))) {
        res.setHeader('connection', 'close');
        return reply(413, {error: 'Request too large.'});
      }
      for await (const _ of req) { /* The connector routes accept no input from the body. */ }
      return reply(200, await pilot[action](owner));
    } catch (error) {
      if (res.destroyed) return;
      return reply(error instanceof BillingError ? error.status : 502, {
        error: error instanceof BillingError ? error.message : 'Slack pilot could not complete the request.'
      });
    }
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const port = Number(process.env.SLACK_PILOT_PORT ?? '8788');
  if (!Number.isInteger(port) || port < 1 || port > 65535) throw Error('Invalid Slack pilot port.');
  const server = createSlackGateway(process.env);
  // TLS belongs to the staging reverse proxy. Never bind this service publicly.
  server.listen(port, '127.0.0.1', () => console.log('SkillType Slack test gateway listening on loopback.'));
}
