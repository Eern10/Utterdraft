# API specification

## Implemented pilot protocol in 1.4

The contracts below describe the longer-term target. The pilot uses one outstanding variable-sized PCM packet instead of fixed 20 ms frames, so the recorder can drain buffered disk writes without a real-time audio callback. Capture owns a local WAV for recovery. Hosted audio starts after local energy detection. A single-use owner-bound ticket lasts 60 seconds. POST /v1/speech/tickets accepts the recovery bearer and an empty body. Upgrade /v1/speech with the returned ticket as bearer. The client sends start with version 1, language, context and vocabulary and awaits ready. Each binary packet contains a big-endian UInt32 sequence starting at one and up to 256000 PCM bytes (16-bit little endian, 16 kHz, mono). Each ack echoes through and can carry a rolling partial string. The client waits for that acknowledgement before sending again. Partials represent recent speech and replace the preview. Finish carries lastSequence. The final reply has raw, formatted and optional warning. Closing the connection cancels the attempt. Failed streams preserve the local audio for explicit batch retry. Limits are eight minutes of uploaded samples, eight sockets and a ten-minute connection deadline per instance. These are process limits, not a distributed quota system.

## Client boundaries

| Interface | Input | Output and ownership |
|---|---|---|
| AudioCapture | Session UUID, device preference | Async sequence of timestamped PCM frames and interruptions. Stop drains, cancel closes immediately. Capture owns the audio tap. |
| SpeechProvider | Audio stream or bounded WAV, language, optional vocabulary hints, cancellation token | Partial and final segments or typed error. Provider owns its request and releases it on cancellation. Local provider can emit only a final. |
| Refiner | Raw text, action, locale, approved vocabulary and tone, optional app category | Proposed text plus model and revision identifiers. Refinement cannot execute tools. |
| TextTarget | Explicit mode invocation and focused editable field | Opaque snapshot with process, element identity and selection. Apply returns inserted, stale target, denied or unsupported. Selection content is read only for Edit. |
| ToolAdapter | Validated tool name/version, typed arguments, scoped grant, execution identifier | Verified result, structured error or unknown outcome. Tool adapter enforces idempotency where the downstream API supports it. |

Transcript fields include session UUID, mode, locale, route, segment sequence and timestamps, raw text, optional refined text, chosen text revision, processing state and insertion result. Missing refined text is valid. History records a failure code and allows explicit retry when authorized audio remains.

## Audio and transport

Lifecycle proceeds from idle to requesting permission, capturing, finishing, processing and completed. Cancellation and failure are terminal for the attempt. A retry gets a new attempt ID under the same draft. The UI shows capture only after the microphone starts. Release stops capture and drains queued frames. Cancel closes capture and provider work, discards late results and prevents insertion. Network failure retains a local draft and offers a fresh explicit cloud retry or offline recognition. A cloud refinement failure offers a labeled raw result.

Keep current POST /dictate WAV compatibility. For streaming, POST /v1/speech/tickets uses a scoped billing principal and a consented route to issue a single-use short-lived bearer bound to one session. WSS /v1/speech uses that bearer at upgrade. The gateway validates quota, version, allowed locale and bounded buffers before dialing the provider. Never log query credentials, audio, or context.

Ordered WebSocket messages:

```json
{"type":"start","version":1,"sessionId":"acbc70fc-3dc1-402f-9dda-8ae846f491d8","language":"en","format":"pcm16le","sampleRate":16000,"channels":1}
{"type":"ready","maxUnackedFrames":50,"frameMs":20}
{"type":"ack","through":40}
{"type":"partial","segment":0,"revision":2,"text":"please send"}
{"type":"finish","lastSequence":47}
{"type":"final","segments":[{"index":0,"startMs":0,"endMs":900,"raw":"Please send it."}]}
```

Audio messages are binary with a four-byte monotonic unsigned sequence in big-endian order followed by 640 audio bytes. Sequence starts at one. The client bounds unsent/unacknowledged frames, and the gateway limits duration and bytes. Buffer exhaustion ends the attempt with a retryable error and preserves recovery audio. Partial updates replace older revisions of the same segment and stay out of the destination editor. Finish is idempotent per session. A cancel message or disconnect aborts upstream processing. Validate final ownership against the current attempt before persisting or inserting. Persist a final once per attempt.

```json
{"type":"error","code":"provider_timeout","retryable":true,"requestId":"req_1"}
```

Use stable codes for device permission denied, unsupported locale, no speech, unauthorized, quota, invalid audio, timeout, cancelled and stale target. HTTP equivalents use 401/403 for auth, 409 for stale intent, 413 for size, 422 for unusable input, 429 for quota and 503 for transient outage. Honor Retry-After for reads. Reuse operation IDs after ambiguous writes and query status before any replay.

## Edit and agent commands

POST /v1/edits takes an authenticated selection submitted explicitly, operation enum, locale, optional target language and tone. It returns source hash, proposed text and request ID. The replacement decision stays on device. On stale focus, keep the proposal open for manual copy or fresh selection.

Agent state is draft → planned → awaiting approval → executing → completed. Additional terminal states are failed and cancelled. An ambiguous downstream write enters needs reconciliation. A model proposes one typed step at a time within the displayed plan and a fixed step/time budget. It cannot create grants. Execution checks the allowlisted tool/version, strict schema, user and resource scope, active grant, visible approved argument hash, expiry and idempotency key immediately before dispatch. Material argument changes return to review.

```json
{"runId":"run_17","stepId":"step_2","tool":"draft.save.v1","arguments":{"title":"Meeting notes","text":"Follow up on Friday."},"idempotencyKey":"run_17:step_2"}
```

A draft save returns the stored draft ID. A connector search returns bounded source references. External mutations require action-bound approval for destination and content, with explicit confirmation for destructive actions. Cancel blocks undispatched steps and asks active providers to cancel. Actions already committed retain their receipt. Tool output and retrieved text are data with provenance. They cannot grant authority.

## Data and security

| Store | Proposed schema and lifecycle |
|---|---|
| Existing files | `<UUID>/draft.json`, optional `audio.wav`. Preserve IDs and raw text, commit index import transactionally, record each imported ID, and permit safe rerun after interruption. Keep originals through rollback. |
| Local SQLite | `draft_index(id PK, created_at, locale, route, state, revision)`, `vocabulary(id PK, locale, phrase, replacement, updated_at, UNIQUE(locale,phrase))`, `memory(id PK, scope, value, provenance, created_at, deleted_at)`. Keep user edits exportable. Do not store provider tokens here. |
| Local agent state | `runs(id PK, state, created_at)`, `steps(run_id, seq, tool, args_hash, state, receipt_ref, UNIQUE(run_id,seq))`, `approvals(id PK, run_id, seq, args_hash, expires_at, consumed_at)`. Reserve the step and consume approval in one transaction before dispatch. |
| Merchant storage | Existing `sales` remains the subscription source. Add `speech_usage(owner, session_id UNIQUE, duration_ms, route, result, created_at)` and expiring scoped tickets with hashed token and one-time consume. Separate preview/test/live. |

Use numbered transactional migrations with foreign keys, schema-version checks, isolated fixtures for upgrade and rollback, and a pre-upgrade backup before production migrations. Minimize audit data and avoid transcript or audio in service logs. Explicitly enable cloud routing and show which data leaves the device. Store recovery/OAuth credentials in Keychain, use short-lived gateway authorization and keep cloud audio temporary with bounded cleanup. Never capture protected fields. Use connector read-only scopes for the first integration. Keep real-provider production configuration distinct from development fixtures.

## Compatibility and example outcomes

The current client sends a WAV body and base64 JSON metadata in X-SkillType-Context. The service caps the body at 16 MiB and currently permits two in-flight calls per process. If writing fails after ASR, both batch and live final replies preserve the raw text and include a warning.

Proposed edit request: `{"operation":"translate","source":"Good morning","targetLanguage":"es","sourceHash":"<sha256>"}`. Response: `{"requestId":"e1","sourceHash":"<sha256>","proposedText":"Buenos días"}`. The client compares the current target identity, range and exact source before replacement. A changed selection returns stale_target locally and retains the preview.

Proposed speech ticket: `{"sessionId":"<uuid>","route":"cloud","language":"en"}` returns `{"ticket":"<opaque>","expiresInSeconds":60}`. Store only a hash, bind it to owner/session/scope and consume atomically at upgrade. Replayed tickets return 401. Separate connection attempts carry fresh attempt IDs. Pad the final short PCM frame and include valid sample count in finish to exclude padding from duration and billing.

Proposed agent policy: hash canonical tool version, arguments, user and destination into the approval record. A changed destination invalidates the grant. On restart, reconcile a dispatched step against its receipt or downstream operation ID. An unresolved side effect requires user review. Initial tools accept a fixed schema with unknown properties rejected. No shell or generic desktop automation tool is exposed.

Version 1.5 implements POST /v1/edits using the billing bearer, a source string up to 12000 UTF-8 bytes, an operation of Rewrite, Summarize, Translate or Format and an optional target language. Success returns proposedText. Missing subscription yields 403, invalid input 422, capacity exhaustion 429 and unavailable writer 503. Source identity and exact-text replacement checks stay on the Mac. The proposed remote agent API remains a design for later multi-device execution. The shipped executor runs locally.
