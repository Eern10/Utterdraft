# Milestone 1 verification

SkillType 1.3 built on Apple silicon macOS 26.5.2. The packaging script ran 41 checks with network access denied for the Mac integration suite. These cover real Whisper recognition on local fixtures, persistence and retry, original text, clipboard preservation, and guarded writes using controlled destination snapshots. Five backend checks also passed, using simulated payment responses and real Whisper with a writing-service fixture. Bash syntax checks and Git whitespace checks passed. The DMG checksum, mounted bundle signature and version were verified.

The packaged app opened. Preferences reported that the microphone would ask on first use and Accessibility access was needed. Physical microphone capture, the real TextEdit write and a real focus-change run remain open.

To close the live acceptance check, enable microphone and Accessibility for the installed build, select a plan in the local payment preview, and open an empty TextEdit document. Press Option–Shift–Space, speak a short sentence and press again. Confirm the text appears at the original cursor. Repeat and move the cursor or switch apps before processing finishes. Confirm the transcript appears in SkillType and the destination receives no text.

## Milestone 1 acceptance rerun · 10 December 2026

The retained outputs/SkillType.app passed all 41 Swift integration checks with network access denied. The nine-word fixture was recognized in order in 0.52 seconds. Use an absolute bundle path with Scripts/test.sh; the relative-path invocation failed to resolve the helper. Five Node backend tests passed, including real local ASR and a fixture writing service. Shell syntax and Git whitespace checks passed. Removing com.apple.FinderInfo from the exported app bundle restored strict deep signature verification. The app launched from outputs.

The built-in microphone was enumerated. A blank TextEdit test document was opened. The automation session reported UI scripting disabled. No physical speech, real TextEdit insertion or real cursor-move outcome was observed. These two interactive acceptance cases remain open.

## Milestone 2 pilot · 10 December 2026

The 1.4 arm64 bundle passed 43 Swift integration checks with network denied. Six Node tests passed with real Whisper, a fixture writer and isolated billing data. The gateway test observed a partial before finish, one complete raw final after writer failure, denial of expired entitlement and ticket reuse, rejection of out-of-order audio, disconnect and fresh-ticket recovery.

A separate compiled Swift client exercised the same LiveSpeech implementation against a loopback gateway. It read a growing speech fixture, displayed a partial before finish, consumed the appended tail, retained the complete original with a warning and cancelled an immediate second attempt. One unpaced run measured 0.42 s to first partial with audio already on disk and 0.45 s from finish to final. These timings exclude speaking time and public network latency. The test-only compile flag enables HTTP exclusively on 127.0.0.1. The shipped client requires TLS.

Reproduce from the source directory with npm ci in Billing, Scripts/test.sh against the built app, and bash Scripts/test-live.sh against the same app. Run the Node tests with TEST_WAV, WHISPER_MODEL and WHISPER_CLI as documented in Billing/README.md. Physical microphone buffering, a deployed WSS endpoint, a production writing model and a multilingual provider cost/quality benchmark remain open. The distributable has preview billing and exercises local speech by default.

## Unified Mac pilot, version 1.5 · 10 December 2026

The build target is arm64 macOS 14. Tests ran on arm64 macOS 26.5.2. The updated integration harness includes expired and mismatched approval rejection, replay-safe draft saving, scoped vocabulary migration and persistence, and wrong-script review for Hindi. The hosted suite covers checkout fixtures, edit validation and authorization, a fixture hosted writer, real Whisper and local WebSocket integration. The Swift live client used a growing WAV and a loopback gateway.

Tests/DeviceWriter.swift exercised Apple's available on-device model with “The meeting is on Friday at 10 am. Bring the project notes.” All four operations produced a preview. The Spanish translation preserved the day and hour but used an incorrect article for “notas”. Human review remains part of replacement. On separate synthesized ASR fixtures, Spanish and French preserved the sentence content with number-format differences. Hindi produced Arabic-script output. The app flags that case for review and prevents automatic insertion. These are single-utterance observations, not language-wide accuracy measurements.

Accessibility permission for the test runner was unavailable. Real cross-app writes and microphone input remain interactive checks. Calendar queries were compiled with the native adapter; no personal calendar permission was requested during automated tests. This machine has no valid Developer ID signing identity, and the packaged billing mode is preview.

Final installed build 1.5 passed all 48 Mac integration checks and all seven Node backend tests passed on this host. The Swift live-client rerun observed a partial at 0.51 seconds with prepared fixture audio, a final 0.50 seconds after finish, and no final on cancellation. The checked bundle passed strict deep local signature verification, replaced the older /Applications/SkillType.app, and launched from that path. Previous running preview processes were left under user control.
