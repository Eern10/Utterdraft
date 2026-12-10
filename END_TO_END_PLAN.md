# End-to-end SkillType plan

This maps the Codex design to the existing SwiftUI/AppKit client and Node gateway. Its FastAPI/Deepgram/PostgreSQL/AWS suggestions describe a greenfield deployment. This branch retains the existing stack and optional Azure adapter; no provider or infrastructure is activated by this note.

| Gate | Present | Still to prove |
|---|---|---|
| Record → transcript | Installed AVFoundation capture and offline Whisper; a live Studio recording saved a transcript | Physical hotkey and microphone acceptance in the updated app |
| Insert once or recover | Original app/window/field/selection validated twice; transcripts saved first; detected secure input blocked | Live successful insertion, app/window switch refusal, secure field, and offline recovery; check Notes, Mail, and browser later |
| Stream + formatting | Authenticated Node WebSocket, local Whisper integration, optional Azure adapter mock-tested, cleanup falls back to raw | Test real provider on a private HTTPS gateway; verify trailing words, cancel, reconnect, typed context, name substitutions and meaning |
| Private beta | Signed local app and preview billing | Browser sign-in/PKCE, quotas, production telemetry, staged deploy, notarization, provider retention confirmation |

Report latency from shortcut release to actual insertion, rate of successful safe insertion, corrections required, and meaning-changing errors. No transcript or audio in routine metrics. Leave content recovery local; never treat a partial transcript as complete.

The secure-field check uses the macOS Accessibility subrole. It does not infer password status from private text and cannot reliably detect fields that do not expose their secure role. If the field or permissions are unavailable the existing insertion path still refuses unverified targets.
