import {access} from 'node:fs/promises';
import {constants} from 'node:fs';
// Presence and file permissions only: no external calls or secret values.
export async function capabilities(mode, env=process.env) {
  const canAccess=(file,flag)=>file ? access(file,flag).then(()=>true,()=>false) : false;
  const [cli,model]=await Promise.all([canAccess(env.WHISPER_CLI,constants.X_OK),canAccess(env.WHISPER_MODEL,constants.R_OK)]);
  let writer=false;
  try {
    const u=new URL(env.LLM_BASE_URL);
    writer=!!env.LLM_MODEL && ['http:','https:'].includes(u.protocol) && !!u.hostname && !u.username && !u.password && !u.search && !u.hash;
  } catch {}
  const speech = env.SPEECH_STREAM_PROVIDER === 'azure'
    ? !!env.AZURE_SPEECH_KEY && /^[a-z0-9]+$/.test(env.AZURE_SPEECH_REGION || '')
    : cli && model;
  return {protocol_version:1, mode, billing_configured:true, speech_configured:speech, writing_configured:writer};
}
