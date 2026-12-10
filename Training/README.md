# Local Whisper tuning (not a shipped model)

Use real human, consented or appropriately licensed audio with verified transcripts. Do not train on workplace calls, SkillType History, credentials, or one synthesized voice. Keep names, notes, audio, manifests, and weights out of Git. The bundled GGML inference model cannot be trained in place. Start from a local Hugging Face safetensors checkpoint and export/validate it separately before any app switch.

Each UTF-8 JSON Lines row requires audio (relative PCM16/mono/16 kHz WAV path), transcript, a pseudonymous speaker key, split (train/validation/test), and permission (consented/licensed). The validator rejects speaker overlap and duplicate audio. These labels record a verified permission decision; they do not grant permission.

Run `python3 Training/finetune.py path/to/manifest.jsonl --validate-only` first. Install Torch, NumPy, Transformers and Accelerate in an isolated environment for training; no hosted logging is enabled. Run with a local model directory, a new output directory outside Git, and a small initial step budget. Review results before continuing. Training and validation are separate from the untouched test split. A successful training run is not a release: score held-out names, SIP codes, negations, and catch false vocabulary substitutions, then measure latency on the Mac. Check redistribution terms for any corpus and derivative weights separately.

Public candidate: [OpenSLR SLR104](https://www.openslr.org/104) provides Hindi–English and Bengali–English code-switched audio; check the license and attribution requirements before use. The domain differs from NOC dictation, so pair a permitted corpus with independently collected support fixtures.
