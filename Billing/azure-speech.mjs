import {BillingError} from './service.mjs';

function localeFor(language, env) {
  if (language === 'auto') {
    const locale = env.AZURE_SPEECH_DEFAULT_LOCALE || 'en-IN';
    if (/^[a-z]{2,3}-[A-Z]{2}$/.test(locale)) return locale;
  } else {
    const locale = {en:'en-IN', hi:'hi-IN', bn:'bn-IN', es:'es-ES', fr:'fr-FR', de:'de-DE', it:'it-IT', pt:'pt-BR', ja:'ja-JP', zh:'zh-CN'}[language];
    if (locale) return locale;
  }
  throw new BillingError('Azure streaming is not configured for this language. Choose a supported language or use offline dictation.',422);
}

export async function openAzureSpeech(meta, env, signal, load = () => import('microsoft-cognitiveservices-speech-sdk')) {
  if (!env.AZURE_SPEECH_KEY || !/^[a-z0-9]+$/.test(env.AZURE_SPEECH_REGION || ''))
    throw new BillingError('Azure Speech is not configured on this gateway.',503);
  const locale = localeFor(meta.language,env);
  let sdk;
  try { sdk = await load(); } catch { throw new BillingError('The Azure Speech SDK is not installed on this gateway.',503); }
  signal?.throwIfAborted();
  const config = sdk.SpeechConfig.fromSubscription(env.AZURE_SPEECH_KEY,env.AZURE_SPEECH_REGION);
  config.speechRecognitionLanguage = locale;
  const stream = sdk.AudioInputStream.createPushStream(sdk.AudioStreamFormat.getWaveFormatPCM(16000,16,1));
  const audioConfig = sdk.AudioConfig.fromStreamInput(stream);
  const recognizer = new sdk.SpeechRecognizer(config,audioConfig);
  let partial = '', failure, closed = false, ending = false, ended = false, endedResolve;
  let failStart;
  const segments = [], seen = new Set();
  const end = new Promise(resolve => { endedResolve = resolve; });
  const fail = () => {
    failure ||= new BillingError('Azure speech recognition stopped. Retry the saved recording.',503);
    failStart?.(failure);
    endedResolve();
  };
  recognizer.recognizing = (_,e) => { partial = String(e.result?.text || ''); };
  recognizer.recognized = (_,e) => {
    const result = e.result;
    if (result?.reason !== sdk.ResultReason.RecognizedSpeech || !result.text?.trim()) return;
    if (result.resultId && seen.has(result.resultId)) return;
    if (result.resultId) seen.add(result.resultId);
    segments.push(result.text.trim());
    partial = '';
  };
  recognizer.sessionStopped = () => { ended = true; if (!ending) fail(); else endedResolve(); };
  recognizer.canceled = (_,e) => { if (e.reason === sdk.CancellationReason.Error) fail(); };
  const close = () => {
    if (closed) return;
    closed = true;
    signal?.removeEventListener('abort',onAbort);
    if (!ending) { try { stream.close(); } catch {} }
    try { recognizer.close(); } catch {}
    try { audioConfig.close?.(); } catch {}
    endedResolve();
  };
  const onAbort = () => { fail(); close(); };
  signal?.addEventListener('abort',onAbort,{once:true});
  let timer;
  try {
    if (meta.vocabulary && typeof meta.vocabulary === 'object') {
      const phrases = Object.values(meta.vocabulary).filter(x => typeof x === 'string' && x.trim() && x.length <= 80).slice(0,64);
      if (phrases.length) {
        const grammar = sdk.PhraseListGrammar.fromRecognizer(recognizer);
        for (const phrase of new Set(phrases)) grammar.addPhrase(phrase.trim());
      }
    }
    await new Promise((resolve,reject) => {
      failStart = reject;
      timer = setTimeout(fail,10000);
      recognizer.startContinuousRecognitionAsync(resolve,fail);
    });
    if (failure) throw failure;
  } catch (e) { close(); throw e; }
  finally { clearTimeout(timer); failStart = undefined; }
  return {
    push(pcm) {
      if (failure) throw failure;
      if (closed || ended || ending) throw new BillingError('Azure stream is no longer accepting audio.',503);
      const copy = new Uint8Array(pcm.length);
      copy.set(pcm);
      stream.write(copy.buffer);
    },
    preview() { return [...segments,partial].filter(Boolean).join(' ').slice(-3000); },
    async finish() {
      if (failure) throw failure;
      if (closed || ending) throw new BillingError('Azure stream is no longer active.',503);
      let timeout;
      try {
        ending = true;
        stream.close();
        await Promise.race([end,new Promise((_,reject) => {
          timeout = setTimeout(() => reject(new BillingError('Azure final transcription timed out. Retry the saved recording.',504)),15000);
        })]);
        if (failure) throw failure;
        const raw = segments.join(' ').trim();
        if (!raw) throw new BillingError('No speech recognized.',422);
        return raw;
      } finally { clearTimeout(timeout); close(); }
    },
    close
  };
}
