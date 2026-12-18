import test from 'node:test';
import assert from 'node:assert/strict';
import {openAzureSpeech} from './azure-speech.mjs';
import {refineTranscript} from './cloud.mjs';

const env={AZURE_SPEECH_KEY:'fake-credential',AZURE_SPEECH_REGION:'centralindia'};
function fakeSDK() {
  let current, config, pcm, frames=[], phrases=[], closed=0;
  const sdk={
    SpeechConfig:{fromSubscription(){return config={};}},
    AudioStreamFormat:{getWaveFormatPCM(...x){pcm=x;return x;}},
    AudioInputStream:{createPushStream(){return {
      write(buffer){frames.push([...new Uint8Array(buffer)]);},
      close(){queueMicrotask(()=>current.sessionStopped?.());}
    };}},
    AudioConfig:{fromStreamInput(){return {};}},
    SpeechRecognizer:class {
      constructor(){current=this;}
      startContinuousRecognitionAsync(success){success();}
      close(){closed++;}
    },
    PhraseListGrammar:{fromRecognizer(){return {addPhrase(p){phrases.push(p);}};}},
    ResultReason:{RecognizedSpeech:1},CancellationReason:{Error:1}
  };
  return {load:async()=>sdk,get current(){return current;},get config(){return config;},get pcm(){return pcm;},get closed(){return closed;},frames,phrases};
}
test('one Azure session accepts exact PCM, vocabulary, partials, and ordered final segments',async()=>{
  const x=fakeSDK();
  const speech=await openAzureSpeech({language:'hi',vocabulary:{sip:'SIP 480'}},env,undefined,x.load);
  const data=Buffer.from([99,10,0,88]).subarray(1,3);
  speech.push(data);
  assert.deepEqual(x.frames,[[10,0]]);
  assert.deepEqual(x.pcm,[16000,16,1]);
  assert.equal(x.config.speechRecognitionLanguage,'hi-IN');
  assert.deepEqual(x.phrases,['SIP 480']);
  x.current.recognizing(null,{result:{text:'Check'}});
  assert.equal(speech.preview(),'Check');
  x.current.recognized(null,{result:{reason:1,resultId:'a',text:'Check SIP 480.'}});
  x.current.recognized(null,{result:{reason:1,resultId:'a',text:'Check SIP 480.'}});
  x.current.recognized(null,{result:{reason:1,resultId:'b',text:'Do not open the ticket.'}});
  assert.equal(await speech.finish(),'Check SIP 480. Do not open the ticket.');
  assert.equal(x.closed,1);
});
test('missing configuration and unsupported languages fail before SDK load',async()=>{
  const noSDK=async()=>assert.fail('SDK was called');
  await assert.rejects(openAzureSpeech({language:'auto'},{},undefined,noSDK),{status:503});
  await assert.rejects(openAzureSpeech({language:'xx'},env,undefined,noSDK),{status:422});
});
test('aborted session closes recognizer and blocks later audio',async()=>{
  const x=fakeSDK(), control=new AbortController();
  const speech=await openAzureSpeech({language:'auto'},env,control.signal,x.load);
  assert.equal(x.config.speechRecognitionLanguage,'en-IN');
  control.abort();
  assert.equal(x.closed,1);
  assert.throws(()=>speech.push(Buffer.from([0,0])),{status:503});
});
test('unavailable refinement preserves the exact transcript',async()=>{
  const raw='SIP 480. Do not open ticket 204.';
  const output=await refineTranscript(raw,{plan:'classic'},{context:{style:'Light cleanup'}},{});
  assert.equal(output.raw,raw);
  assert.equal(output.formatted,raw);
  assert.match(output.warning,/unavailable/);
});
