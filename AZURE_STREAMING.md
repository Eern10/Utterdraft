# Optional Azure streaming in SkillType

The Mac stays on offline Whisper by default. With Cloud mode separately configured and explicitly selected, the existing authenticated WebSocket carries signed 16-bit mono PCM at 16 kHz. In Azure mode one continuous recognition session consumes those frames and supplies partial text on packet acknowledgements. On finish, the gateway joins final segments and uses the existing optional text refinement. Azure remains disabled when the provider is not selected. No silent cloud fallback or migration is performed.

Install the optional Microsoft SDK in the staging gateway's post-npm-ci step: npm install --no-save --package-lock=false microsoft-cognitiveservices-speech-sdk@1.53.0. Configure SPEECH_STREAM_PROVIDER=azure, AZURE_SPEECH_REGION and AZURE_SPEECH_KEY through the server environment or secret manager. Do not put keys in the app, Git, logs, or chat. The status screen only reports configuration, not connectivity. HTTP batch transcription and the default WebSocket path continue to use Whisper.

Select a language explicitly when comparing accuracy. Mac Auto maps to AZURE_SPEECH_DEFAULT_LOCALE (en-IN by default); this adapter does not implement live auto-detection or claim support for code-switching. The phrase list contains a limited number of authorized custom vocabulary values; foreground app names are only used in existing opt-in LLM refinement, not sent to Azure Speech.

Before rollout: use authorized Azure test credentials on a private HTTPS gateway; test long and short recordings, silence, mixed speech, cancellation, disconnect, interim/final latency, accuracy, and source/edited transcript parity. Do not promote based on fixture tests alone.
