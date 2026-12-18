# Offline speech models

Whisper Base stays the default. A separately installed multilingual Whisper Large v3 Turbo model can be selected in **Preferences → System → Dictation**, under **Higher accuracy model (Whisper Turbo)**. The indicator at the bottom of the sidebar shows which model is selected. Turbo can take longer and is not a guarantee of better output on every clip. If Turbo cannot transcribe a clip, the app retries with Base. Noise reduction also remains optional and runs before local recognition.

Place the verified quantized model at `~/Library/Application Support/SkillType/Models/ggml-large-v3-turbo-q5_0.bin`. The [pinned whisper.cpp model file](https://huggingface.co/ggerganov/whisper.cpp/blob/fb5ed9369c26eaf08392504d8446da431e0fffb9/ggml-large-v3-turbo-q5_0.bin) lists SHA-256 `394221709cd5ad1f40c46e6031ca61bce88931e6e088c188294c6d5a55ffa7e2`. Keep model binaries, test audio, and transcriptions out of Git.

This is a local pretrained model, not a system that retrains on user recordings. The optional cloud speech route and Claude MCP are unchanged. Compare the same audio when measuring substitutions, omissions, insertions and latency. Singing over music is a separate test from dictation.
