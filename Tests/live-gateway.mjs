import http from 'node:http';
import {writeFileSync} from 'node:fs';
import {attachSpeech} from '../Billing/stream.mjs';
import {customer} from '../Billing/service.mjs';
const server = http.createServer(async (req,res) => {
  if (req.url !== '/v1/speech/tickets') return res.writeHead(404).end();
  try { const token = await gateway.ticket(customer(req.headers.authorization)); res.end(JSON.stringify(token)); }
  catch { res.writeHead(401).end(); }
});
const status = async () => ({payload:Buffer.from(JSON.stringify({plan:'classic',until:Date.now()/1000+120})).toString('base64')});
const gateway = attachSpeech(server, {status}, {...process.env,LLM_BASE_URL:''});
server.listen(0,'127.0.0.1',()=>writeFileSync(process.argv[2],String(server.address().port)));
