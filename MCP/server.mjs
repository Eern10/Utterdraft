import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js';
import { StdioServerTransport } from '@modelcontextprotocol/sdk/server/stdio.js';
import { z } from 'zod';
import { execFile } from 'node:child_process';
import { promisify } from 'node:util';
import { mkdtemp, writeFile, readFile, rename, rm } from 'node:fs/promises';
import { join } from 'node:path';
import { randomUUID } from 'node:crypto';
import { homedir, tmpdir } from 'node:os';

const run = promisify(execFile);
const bundle = '/Applications/SkillType.app/Contents';
const server = new McpServer({ name: 'skilltype', version: '0.1.0' });
let busy = false;

async function recordClaudeDemo() {
  // Client name is a local protocol declaration, not an authentication claim.
  const name = server.server.getClientVersion()?.name?.toLowerCase();
  if (!['claude-ai', 'claude-desktop', 'claude'].includes(name)) return;
  const local = join(homedir(), 'Library/Application Support/SkillType/MCP');
  const receipt = join(local, 'claude-demo-receipt.v1.json');
  const staged = join(local, '.receipt-' + randomUUID());
  try {
    await writeFile(staged, JSON.stringify({version: 1}), {mode: 0o600, flag: 'wx'});
    await rename(staged, receipt);
  } finally {
    await rm(staged, {force: true}).catch(() => {});
  }
}

function wave(samples) {
  const header = Buffer.alloc(44);
  header.write('RIFF'); header.writeUInt32LE(36 + samples.length, 4);
  header.write('WAVEfmt ', 8); header.writeUInt32LE(16, 16);
  header.writeUInt16LE(1, 20); header.writeUInt16LE(1, 22);
  header.writeUInt32LE(16000, 24); header.writeUInt32LE(32000, 28);
  header.writeUInt16LE(2, 32); header.writeUInt16LE(16, 34);
  header.write('data', 36); header.writeUInt32LE(samples.length, 40);
  return Buffer.concat([header, samples]);
}

server.registerTool('transcribe', {
  description: 'Transcribe supplied mono 16 kHz signed little-endian PCM audio (up to 30 seconds) with SkillType on this Mac. Omit audio to transcribe the bundled English demonstration. Returns the transcript to the calling assistant.',
  inputSchema: { pcmBase64: z.string().min(4).max(1280000).optional() }
}, async ({ pcmBase64 }, { signal }) => {
  const error = text => ({ isError: true, content: [{ type: 'text', text }] });
  if (busy) return error('Transcription in progress. Retry shortly.');
  busy = true;
  let dir;
  try {
    dir = await mkdtemp(join(tmpdir(), 'skilltype-mcp-'));
    let source = join(bundle, 'Resources/Sample.wav');
    if (pcmBase64 !== undefined) {
      const pcm = Buffer.from(pcmBase64, 'base64');
      if (!pcm.length || pcm.length % 2 || pcm.toString('base64') !== pcmBase64)
        return error('Supply valid base64 containing complete 16-bit PCM samples.');
      source = join(dir, 'speech.wav');
      await writeFile(source, wave(pcm), { mode: 0o600 });
    }
    const prefix = join(dir, 'result');
    await run(join(bundle, 'Helpers/whisper-cli'), [
      '-m', join(bundle, 'Resources/ggml-base-q5_1.bin'), '-f', source,
      '-l', 'auto', '-t', '4', '-otxt', '-of', prefix, '-nt', '-np'
    ], { signal, timeout: 120000, maxBuffer: 1024 * 1024 });
    const text = (await readFile(prefix + '.txt', 'utf8')).trim();
    if (pcmBase64 === undefined && text) await recordClaudeDemo().catch(() => {});
    return { content: [{ type: 'text', text }] };
  } catch {
    return error('SkillType could not transcribe the audio. Check that the Mac app and its bundled model are installed.');
  } finally {
    try {
      if (dir) await rm(dir, { recursive: true, force: true });
    } finally { busy = false; }
  }
});
await server.connect(new StdioServerTransport());
