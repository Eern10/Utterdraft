# Read-only Slack pilot

Off by default. No production rollout. Keep the gateway private except the registered HTTPS OAuth callback; restrict access to a test account. No message bodies, emails, or tokens are returned to the Mac. The test reads at most one message from the configured public test channel and returns only access success and whether it was empty.

## Integrated billing test gateway

1. Create a Slack app in a dedicated test workspace. Give its bot the sole scope `channels:history` and add it to the test channel. This Slack bot scope can read public channels it is added to, so do not add it anywhere else. The SkillType backend pins one workspace and one channel.
2. Set `BILLING_MODE=test`, `SLACK_PILOT_ENABLED=1`, `SLACK_CLIENT_ID`, `SLACK_CLIENT_SECRET`, `SLACK_REDIRECT_URI`, `SLACK_PILOT_TEAM`, `SLACK_PILOT_CHANNEL`, and `SLACK_PILOT_OWNER_SHA256` in the test gateway's private environment. The owner value is the SHA-256 hex fingerprint of a test SkillType recovery key, not the key itself. Store credentials in a secret manager; never commit or paste them into chat. OAuth redirect must be the registered HTTPS URL ending in `/v1/connectors/slack/callback`. Use a single gateway instance and don't log callback query strings.
3. Configure the test Mac build to use that gateway and its test SkillType account. In Settings → Connectors, connect Slack in the browser, return to the app, then click Test Slack access. Disconnect clears the memory-only token; remove the app from Slack to revoke the workspace's installation. The OAuth connection is deliberately lost on gateway restart. No live workspace access was exercised by automated tests.

## Standalone Slack test gateway (no Razorpay)

Use Node.js 22.13 or newer and run `node Billing/slack-gateway.mjs`. The service does not initialize billing, create a database, expose checkout or cloud speech routes, or require Razorpay keys. It is opt-in and listens only on `127.0.0.1` (default port 8788; override with `SLACK_PILOT_PORT`).

- Use the same test workspace, channel, Slack credentials, HTTPS redirect, and `SLACK_PILOT_ENABLED=1` described above. Do not set `BILLING_MODE=live`. Generate an independent 256-bit pilot key as 64 lowercase hexadecimal characters and store it privately. Set `SLACK_PILOT_OWNER_SHA256` to the SHA-256 of the UTF-8 hex text, not the key itself. Do not reuse a billing recovery key.
- Use one instance behind an approved HTTPS reverse proxy. Only forward the callback path and the four pilot routes. Protect the desktop routes with the pilot key; do not log Authorization headers, query strings, or request bodies. Register the exact HTTPS callback with Slack. Slack OAuth state and its bot token remain in memory.
- The four desktop routes (`start`, `status`, `test`, `disconnect`) accept a POST with the pilot key as a bearer token and no parameters. Run `node --test Billing/slack-gateway.test.mjs` for a loopback HTTP check with a fake Slack provider.
- The Mac card currently uses the billing configuration. A separate Mac gateway URL and Keychain entry are needed before using this mode from SkillType. This server has not been deployed or tested against a live Slack workspace.

References: [OAuth installation](https://docs.slack.dev/authentication/installing-with-oauth/), [conversations.history](https://docs.slack.dev/reference/methods/conversations.history/).
