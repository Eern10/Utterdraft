import {WebSocketServer} from 'ws';
import {Readable} from 'node:stream';
import {randomBytes} from 'node:crypto';
import {BillingError, customer, digest} from './service.mjs';
import {dictate, refineTranscript} from './cloud.mjs';
import {openAzureSpeech} from './azure-speech.mjs';

function wave(pcm) {
  const header = Buffer.alloc(44);
  header.write('RIFF'); header.writeUInt32LE(pcm.length + 36, 4);
  header.write('WAVEfmt ', 8); header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20); header.writeUInt16LE(1, 22);
  header.writeUInt32LE(16000, 24); header.writeUInt32LE(32000, 28);
  header.writeUInt16LE(2, 32); header.writeUInt16LE(16, 34);
  header.write('data', 36); header.writeUInt32LE(pcm.length, 40);
  return Buffer.concat([header, pcm]);
}

export function attachSpeech(server, service, env = process.env, azureFactory = openAzureSpeech) {
  const tickets = new Map();
  const sockets = new WebSocketServer({noServer:true, maxPayload:256004, perMessageDeflate:false});
  async function ticket(owner) {
    const status = JSON.parse(Buffer.from((await service.status(owner)).payload, 'base64'));
    if (!(status.until > Date.now()/1000)) throw new BillingError('Subscription required.',403);
    for (const [id, entry] of tickets) if (entry.until <= Date.now()) tickets.delete(id);
    if (tickets.size >= 256) throw new BillingError('Speech service busy.',429);
    const token = randomBytes(32).toString('hex');
    tickets.set(digest(token), {owner, until:Date.now()+60000});
    return {ticket:token, expiresInSeconds:60};
  }
  server.on('upgrade', (req, socket, head) => {
    if (req.url !== '/v1/speech' || req.headers.origin || sockets.clients.size >= 8) return socket.destroy();
    let key;
    try { key = customer(req.headers.authorization); } catch { return socket.destroy(); }
    const entry = tickets.get(key);
    tickets.delete(key);
    if (!entry || entry.until <= Date.now()) return socket.destroy();
    sockets.handleUpgrade(req,socket,head,ws => session(ws,entry.owner));
  });
  function session(ws, owner) {
    const frames = [];
    const controller = new AbortController();
    let size = 0, sequence = 0, busy = false, meta, lastPreview = 0, azure, status;
    const deadline = setTimeout(() => ws.terminate(), 10*60*1000);
    ws.on('error', () => ws.terminate());
    ws.on('close', () => { clearTimeout(deadline); controller.abort(); azure?.close(); frames.length = 0; });
    const send = value => { if (ws.readyState === 1) ws.send(JSON.stringify(value)); };
    async function recognize(pcm, metadata, preview = false) {
      const req = Readable.from([wave(pcm)]);
      req.headers = {'x-skilltype-context':Buffer.from(JSON.stringify(metadata)).toString('base64')};
      return dictate(req, service, owner, env, controller.signal, preview);
    }
    ws.on('message', async (data, binary) => {
      if (busy) return ws.close(1008,'Wait for acknowledgement');
      busy = true;
      try {
        if (!binary) {
          if (data.length > 8192) throw Error();
          const m = JSON.parse(data);
          if (!meta && m.type === 'start' && m.version === 1 && /^(auto|[a-z]{2,3})$/.test(m.language)) {
            meta = {language:m.language, context:m.context || {}, vocabulary:m.vocabulary || {}};
            if (env.SPEECH_STREAM_PROVIDER === 'azure') {
              status = JSON.parse(Buffer.from((await service.status(owner)).payload,'base64'));
              if (!(status.until > Date.now()/1000)) throw new BillingError('Active subscription required.',403);
              if (status.plan === 'basic') meta.vocabulary = {};
              azure = await azureFactory(meta,env,controller.signal);
            }
            send({type:'ready'});
          } else if (meta && m.type === 'finish' && m.lastSequence === sequence && size) {
            const result = azure
              ? await refineTranscript(await azure.finish(),status,meta,env,controller.signal)
              : await recognize(Buffer.concat(frames), meta);
            send({type:'final', ...result}); ws.close(1000);
          } else throw Error();
        } else {
          if (!meta || data.length <= 4 || data.length % 2 || data.readUInt32BE(0) !== sequence + 1) throw Error();
          if (size + data.length - 4 > 480*32000) throw new BillingError('Recording exceeds eight minutes.',413);
          const pcm = data.subarray(4); size += pcm.length; sequence++;
          if (azure) {
            azure.push(pcm);
            send({type:'ack', through:sequence, partial:azure.preview() || undefined});
            return;
          }
          frames.push(pcm);
          let partial;
          if (size - lastPreview >= 64000) {
            lastPreview = size;
            let start = frames.length, bytes = 0;
            while (start && bytes < 192000) bytes += frames[--start].length;
            try { partial = (await recognize(Buffer.concat(frames.slice(start)).subarray(-192000), {language:meta.language}, true)).raw; }
            catch (e) { if (e.status !== 422) throw e; }
          }
          send({type:'ack', through:sequence, partial});
        }
      } catch (e) {
        send({type:'error', message:e instanceof BillingError ? e.message : 'Speech stream failed. Retry the saved recording.'});
        ws.close(1008);
      } finally { busy = false; }
    });
  }
  return {ticket};
}
