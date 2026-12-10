# Implementation audit and gap analysis

Scope: existing canonical SkillType 1.5 Swift/AppKit source and Node gateway. Preserve one release app and the current bundle identity, history and offline path. The separately retained QR preview is not a release target or a dependency.

## Source map
- Shell and shared state: `Sources/Main.swift`, `Views.swift`, `Studio.swift`.
- Capture, local ASR, recovery and insertion: `Studio.swift`, `Desktop.swift`, `Engine.swift`, `Library.swift`, `LiveSpeech.swift`, `Cloud.swift`.
- Edit and approved commands: `Productivity.swift`, `ProductivityViews.swift`, `Desktop.swift`, `CalendarSource.swift`. This is a bounded single workflow, not an unrestricted model executor.
- User data: `Memory.swift` and `Phrasebook.swift` for vocabulary, draft JSON/audio ownership in `Library.swift`, preferences in UserDefaults, entitlement secret in Keychain.
- Backend: `Billing/server.mjs` composes subscriptions/webhooks (`service.mjs`), batch/live speech (`cloud.mjs`, `stream.mjs`), writing (`edit.mjs`) and configuration status (`health.mjs`). `BackendConnectionStatus.swift` shows readiness in the same app. Health is neither authentication nor a claim of downstream provider reachability.

## Gaps and decisions
1. **Milestone 1 acceptance:** test on the actual Mac from the same installed app. Use a fresh TextEdit document, allow Microphone and Accessibility only if prompted, and dictate “Keep ticket 204 open until five.” Record the actual recognized text, whether it reached the starting cursor, and whether History saved it. Repeat while moving focus before finalization: the target must receive no unintended insertion, and the transcript must remain in History. Repeat offline and record observed recovery. Stop on a failure, fix the smallest responsible module and retest before advancing.
2. **Storage:** do not rewrite draft/audio ownership into SQLite. Add versioned, transactional indices or scoped tables behind the current library only when there is a measured need; test old fixtures, idempotency and recovery without editing the original store. Existing UserDefaults and JSON are an explicit interim deviation.
3. **Model and API compatibility:** preserve deployed endpoint and response shapes while introducing versioned contracts. Do not rename legacy subscription or batch routes without a compatibility period. Hosted usage accounting, rate limits and provider adapters need design, tests and operational ownership before production. Test prices are not final entitlements.
4. **Permissions:** keep local processing independent of auth/backend availability. Model responses are proposals. No new calendar, file or third-party write until exact action/arguments/destination authorization and a recorded result are implemented. Do not use recordings/history as a training corpus without consent.
5. **Release:** validate with a private HTTPS/WSS test gateway, configured inference, and Razorpay Test Mode. Run physical input and downstream-provider checks before claiming commercial readiness. No real keys, production payments or paid infrastructure are authorized by this audit.

The existing architecture, API, database, roadmap and testing notes remain the source contracts. See FEATURE_STATUS.md for evidence levels and SECURITY_AND_PRIVACY.md for the data boundaries.
