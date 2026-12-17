import assert from 'node:assert/strict';
import {Client} from '@modelcontextprotocol/sdk/client/index.js';
import {StdioClientTransport} from '@modelcontextprotocol/sdk/client/stdio.js';
import {mkdtemp, mkdir, readFile, stat} from 'node:fs/promises';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
const home = await mkdtemp(join(tmpdir(),'skilltype-claude-fixture-'));
const path = join(home,'Library/Application Support/SkillType/MCP');
await mkdir(path,{recursive:true});
const receipt = join(path,'claude-demo-receipt.v1.json');
for(const name of ['skilltype-check','claude-ai']) {
  const client = new Client({name,version:'1'});
  await client.connect(new StdioClientTransport({command:process.execPath,args:['server.mjs'],env:{...process.env, HOME:home}}));
  try {
    assert.deepEqual((await client.listTools()).tools.map(t=>t.name),['transcribe']);
    assert.equal((await client.callTool({name:'transcribe',arguments:{pcmBase64:'!!!!'}})).isError,true);
    await assert.rejects(stat(receipt),{code:'ENOENT'});
    assert.match((await client.callTool({name:'transcribe',arguments:{}})).content[0].text,/country/i);
    if(name==='claude-ai') {
      assert.deepEqual(JSON.parse(await readFile(receipt,'utf8')),{version:1});
      assert.equal((await stat(receipt)).mode&0o777,0o600);
    } else await assert.rejects(stat(receipt),{code:'ENOENT'});
  } finally { await client.close(); }
}
console.log('PASS: local transcription and Claude-only demo receipt');
