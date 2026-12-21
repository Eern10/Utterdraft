# UtterDraft local transcript review

After transcription, open **Studio → Transcript Review → Review with AI**. This feature uses its own LangGraph workflow and a locally run Qwen model through Ollama. It does not use Apple Intelligence. The model is pretrained; the workflow and its local recall are part of UtterDraft.

The graph retrieves relevant terms from the approved Dictionary, asks the model to format the transcript, and checks for changed words/numbers. It can retry an unsafe response once. UtterDraft checks the output again before offering a preview. Only **Use suggestion** changes the edited draft; the original recognition is preserved. Dictionary suggestions still work without the model.

The graph has no History, audio, cloud API, or write tools. No tracing or proxy is used. Model traffic is directed only to the loopback address 127.0.0.1. Text is not used for model training.

## Local setup

Install Python 3.11 or newer and Ollama for macOS. From the repository, create a dedicated environment and install the pinned graph dependency:

    python3 -m venv "$HOME/Library/Application Support/UtterDraft/ReviewAgent/.venv"
    "$HOME/Library/Application Support/UtterDraft/ReviewAgent/.venv/bin/pip" install -r ReviewAgent/requirements.txt

Start Ollama locally (do not expose it publicly), then pull the local model:

    ollama pull qwen2.5:1.5b

Ollama and the model are optional for the rest of the app. This small model is a starting point for low-memory Macs; real multilingual quality should be measured before using a larger model by default.

**Optional audio retry:** Enable **Retry short, unclear Studio takes once** to allow one more offline transcription pass before normal audio deletion. The alternate is shown separately. Imports, long takes, hosted speech, shortcuts and spoken commands do not use this path.

## Mac 1.5.1

When both `ollama/bin/ollama` and `models/` exist under `~/Library/Application Support/UtterDraft/ReviewAgent/`, review starts a private loopback server with that model store and shuts it down after review. A separate running Ollama instance on port 11434 is left alone. If the private store lacks the model, install it into that store. Without the private runtime, review uses the local server on port 11434.

Swift sends only Dictionary entries applied to this draft. The graph selects up to eight matches against the text before spelling correction. Malformed or unsafe generations get one retry. Connection errors and missing models skip generation retries. The input limit is 3,600 UTF-8 bytes.

Run the offline graph tests from the repository root with

    "$HOME/Library/Application Support/UtterDraft/ReviewAgent/.venv/bin/python3" -B -m unittest discover -s ReviewAgent

## Mac 1.5.2

For an automatically corrected draft, review checks whether applying the current spelling rules to the original recognition (with optional cleanup) exactly reproduces the displayed text. If so, it retrieves terms from the pre-correction wording while formatting the displayed text. Otherwise it uses only the current edit. The preview or the no-change message shows the number of retrieved Dictionary matches when present.
