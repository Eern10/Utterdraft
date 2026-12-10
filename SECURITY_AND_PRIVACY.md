# Security and privacy

- Local dictation and draft recovery remain independent of network and subscription availability. Hosted speech and hosted editing are explicit routes, and destination-app context is optional.
- Keep the subscription recovery credential in macOS Keychain. Keep merchant keys, signing private keys and provider credentials server-side, outside repository and ordinary logs. The app gets only the HTTPS origin and entitlement verification public key.
- Use TLS and WebSocket upgrade handling for deployed services. Enforce server-side entitlement and limits, and keep test/live keys and databases separate. Do not interpret /healthz as a provider check. Never log audio, prompts, recovery keys, request bodies or selection text as part of routine diagnostics.
- Only apply an edit to its verified original selection. Preserve text and recoverable audio on failure. Require exact approval for each agent write; allow only validated registered actions and record their outcome without secrets.
- Before beta: review deletion/retention, staged key rotation, off-device backup and rollback, permission denial, rate-limit behavior and provider-error handling. See SECURITY.md for the current implementation notes.
