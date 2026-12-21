# Plans

Milestone 1 builds on the 1.2 Git baseline. Preserve interrupted microphone drafts, revalidate focus immediately before insertion, and record automated and hands-on acceptance evidence. Track TextEdit and physical microphone validation separately. Subsequent milestones follow the approved roadmap.

## Repository review · 10 December 2026

Use the nested Git repository in outputs/SkillType-Source. Its main branch was clean at 3aef9de before this documentation review. The working baseline is 1.3, built on the 1.2 billing baseline. Sibling preview and Stilltype sources are separate exports. The work directory contains build caches, mounted build copies, logs and speech fixtures. No preview merge is required for the first gate.

| Area | Observed state | Engineering consequence |
|---|---|---|
| Client | SwiftUI views, AppKit lifecycle, Carbon shortcut, AVAudioRecorder, AX target snapshot and local draft library | Retain existing entry points, draft IDs and bundle identity. |
| Backend | Node built-ins, SQLite sales, HTTPS client, Node HTTP service behind TLS, browser checkout assets and optional batch inference | Keep current wire compatibility. Configure TLS termination and private inference separately in staging. |
| Build | Shell/Swift compiler scripts and pinned whisper.cpp 1.9.6, Base Q5_1 checksum, Metal build for arm64/macOS 14 | No first-party SwiftPM, npm, Cargo or Python app manifest. Upstream example manifests belong to the dependency. |
| Host | arm64 macOS 26.5.2, Command Line Tools, Swift 6.3.3, Node 26.14.0, Python 3.15.3. Default pip lists pip only. Separate build-tool environment under work/deps/tools | Cached CMake must be placed on PATH for a rebuild. Rust, Cargo, Docker, SwiftLint and FFmpeg were absent from PATH. No new toolchain needed for baseline acceptance. |
| Configuration | Bundled Billing.json selects preview. Environment check inspected variable names only. No Razorpay or SkillType-prefixed variables visible in the shell | A local checkout cannot establish a live mandate. Merchant and inference credentials belong in separate staging configuration. |
| Evidence | Existing Swift integration harness, Node billing and cloud tests, recorded 41 Mac checks and five backend checks | Historical evidence, not a new test run. Physical microphone, TextEdit and focus-change checks remain open. |

### Next approval

Approve the remaining milestone 1 acceptance run on the retained 1.3 build. Record OS, bundle path/version, shortcut, permission state, intended field, resulting text and saved draft for both successful insertion and changed focus. Stop and report each case as pass, fail or blocked. If a case fails, propose the smallest repair in Studio, Desktop or Engine with a regression test. Streaming begins under a separate milestone approval.

Current Mac can exercise capture, local recognition, batch fixtures and real Mac editors. macOS 14 needs a separate installation. Windows capture and writing need a Windows host and representative editors. iOS keyboard/host handoff needs a device and full Xcode. No compatibility or comparative accuracy claim follows from the current evidence.

## 1.5 handoff

The canonical app now includes all three mode entry points. Version 1.5 uses a bounded local search workflow with a private calendar or picked-file source and one approved draft write. Remaining release gates include real cursor and microphone acceptance, real calendar consent, staging model and merchant tests, supported-OS and multilingual quality matrices, and notarized distribution. Windows and iOS require separate native implementations and device evidence.

## Mac 1.5.1 local review

Scope covers private Ollama startup, applied Dictionary matches, bounded generation retry and review feedback. Preserve user approval and the existing bundle and draft locations.

Verified with Scripts/build.sh, Scripts/test.sh (79 checks), and nine ReviewAgent unit tests. Live Qwen checks preserved SIP 480, 5:30 and an approved name. The Swift bridge completed while a test listener occupied port 11434 without contacting that listener. The extracted archive passed strict deep signature verification. Manual Studio interaction and wider multilingual model quality remain open.

## Mac 1.5.2 microphone review

Corrected the loss of retrieval context when dictation had already applied a spelling rule. Verified the staged Mac bundle with 82 Swift/integration checks and nine graph checks. A synthetic sentence played through Mac speakers and captured by the built-in microphone produced an approved BlueLantern spelling and one Dictionary match in Studio. Also verified preview, approval, persisted edits, and preservation of the raw recognition. Removed both test drafts and the temporary entry. Human voice quality remains untested.

## Mac 1.5.3 Studio speech detection

Restored local voice activity detection for Studio microphone recordings after a diagnostic bypass. Leave file imports and hosted routes unchanged. Studio retains audio for retry on no-speech failures. Scripts/test.sh passed 83 checks including a microphone retry with audible hum. Scripts/test-speech-activity.sh passed with Base and Turbo on fan noise alone and mixed with speech, with cleanup on and off. Nine graph tests passed. These fixtures do not establish accuracy for a particular speaker.
