# Feature status: unified Mac pilot
Status distinguishes source, automated verification, and manual acceptance. The installed pilot is not a commercial release.

| User journey | Existing implementation | Evidence and remaining gate |
|---|---|---|
| Dictate into an editor | One SwiftUI shell; configurable Carbon shortcut, AVFoundation capture, local Whisper, partials, transcript recovery, guarded Accessibility insertion and manual copy. | Automated fixtures exercise recognition, draft recovery and target checking. Still record a physical microphone run, successful TextEdit insertion and a changed-cursor refusal. |
| AI Edit | Selected-text capture, preview/replacement, on-device writing where supported, optional hosted edit. | Prior on-device model smoke checks and local backend fixture tests. Real selection/preview/apply and changed-selection acceptance follow the dictation gate. |
| Personalization | Language-scoped SQLite vocabulary; local settings and snippets; draft JSON remains authoritative. | Migration fixtures exist. Still verify old library recovery, explicit cleanup, app-specific preferences and shared retrieval policies before expanding persistence. |
| Agent Command | Bounded search of History, a picked text file or permitted Apple Calendar; approved draft saving. | Approval/replay fixture tests exist. No general execution engine, external search, notes integration or approved calendar write. Live calendar consent is unverified. |
| Hosted services | One Node gateway for batch and WebSocket speech, optional writing, and backend status. | Nine backend tests passed, including real Whisper over loopback, fixture writing and billing, and a real local HTTP health check. No hosted TLS deployment, provider comparison, measured cost or persistent per-account usage limits. |
| Billing | Three test-price tiers, Razorpay adapter, signed entitlements, lifecycle reconciliation and Keychain recovery key. | Simulations and unsigned webhook rejection passed. No real Test Mode checkout, merchant lifecycle certification, or live payments. |
| Distribution | Signed locally for Apple silicon. | Fresh public notarized installer and Windows/iOS clients are not available. |

**First open milestone:** physical Mac dictation, guarded insertion and offline recovery. Later features in the pilot are not a waiver of the acceptance order.
