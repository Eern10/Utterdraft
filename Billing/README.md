# Merchant deployment and speech routing

The downloadable app is a local billing preview. Its simulated success cannot produce a signed entitlement accepted by a connected build. The preview does not contact Razorpay. No merchant keys belong in the app or repository.

## Connect Razorpay

1. Enable subscriptions on the merchant account. In the Razorpay dashboard create three INR plans with monthly period, interval 1, prices 9900, 19900 and 29900 paise. The server verifies these against the provider. Use test-mode IDs first. A mandate permits at most 12 monthly charges; the customer can cancel before the next charge. After the final paid period they can authorize a new subscription.
2. Use Node 24.2 or later and run `npm ci --omit=dev` in Billing. On the merchant server run `node make-key.mjs /secure/path/entitlement.pem`. Back up the private key and SQLite database. The script prints the **public** verification key. Use separate signing keys, database directories and Razorpay credentials for test and live.
3. Configure server environment variables `BILLING_MODE=test`, `RAZORPAY_KEY_ID`, `RAZORPAY_KEY_SECRET`, `RAZORPAY_WEBHOOK_SECRET`, `SIGNING_KEY_FILE`, `BILLING_DATA_DIR`, `PLAN_BASIC`, `PLAN_CLASSIC`, and `PLAN_STANDARD`. Run one persistent `node server.mjs` process behind a TLS reverse proxy on a dedicated origin. Default bind is 127.0.0.1:8787. Serve endpoints at the origin root, enforce request rate limits and request size limits, and disable logging of authorization headers, bodies and context. Keep the database on persistent storage.
4. Register `https://YOUR-HOST/webhook` with the same webhook secret. Subscribe to all subscription lifecycle events, especially authenticated, activated, charged, pending, halted, cancelled and completed. The callback, signed webhook and authenticated refresh reconcile provider records. Access requires a paid current-period invoice and a captured, unrefunded payment matching the plan price. Duplicate events reconcile the same records. A refund is reflected at next refresh; an offline receipt lasts up to the end of its verified period. If a creation request times out with an unknown outcome, reconcile the stored attempt with the provider using its notes before clearing a reservation.
5. Create a public app config containing only `{"mode":"test","endpoint":"https://YOUR-HOST","publicKey":"BASE64_PUBLIC_KEY"}`. Set `SKILLTYPE_BILLING_CONFIG` to its path when running Scripts/package.sh. Test all three mandates, declined and delayed payments, cancellation, renewal, restore, webhook retries and a refund with the merchant account. For production use separate live settings, the matching app verification key, Developer ID and notarization. Never distribute a preview or test build as a live storefront.
6. Users can copy their recovery key in Plans after starting checkout. Treat it as a password: its holder can restore access or cancel renewal. macOS Keychain stores it. The app checks the signature and account on each entitlement and evaluates the end date locally. Cancellation is immediate for an unstarted mandate, or at period end for a current paid active subscription. To change tiers, cancel and wait until the paid period ends.

[Subscription integration](https://razorpay.com/docs/payments/subscriptions/integration-guide/) · [Subscription invoices](https://razorpay.com/docs/api/payments/subscriptions/fetch-invoices/) · [Webhook validation](https://razorpay.com/docs/webhooks/validate-test/)

## Optional hosted dictation

The Mac client records 16 kHz mono PCM. In hosted mode microphone recordings use a single-use speech ticket and stream PCM over WSS after local voice gating. Configure the TLS proxy to forward WebSocket upgrades at /v1/speech and allow sessions up to ten minutes. Use one gateway process for this in-memory ticket implementation. Imports and explicit retries still use the batch route. Entry point: POST /dictate, audio/wav, bearer recovery key, X-SkillType-Context containing base64 JSON with language, destination app, user vocabulary and tone. The server verifies current entitlement before processing. The eight-minute client limit keeps uploads bounded.

Set WHISPER_CLI and WHISPER_MODEL to the absolute paths to a compatible executable and model on the server. The compatible checkpoint may be replaced by a fine-tuned model; no fine-tuning was performed here. The writing stage uses a dedicated Ollama-compatible inference endpoint. Configure LLM_BASE_URL and LLM_MODEL, provision the model on that host, keep it private and measure latency there. Classic and Standard users can select Light cleanup to send the raw text and context to this model for punctuation, fillers and self-corrections. Original returns raw recognition. Vocabulary and tone persist on the client. The routing service uses that context per request and removes temporary audio on completion. The app retains raw and formatted versions and uses the existing Accessibility insertion and manual copy fallback.

The delivered native client targets macOS on Apple silicon. Windows and iOS clients, model training and hosted infrastructure are outside this build.

## Verification

Run `node --test service.test.mjs` for the deterministic provider fixtures. For the speech route test, set TEST_WAV to a recording of “Please send the revised project notes before Friday morning”, plus WHISPER_CLI and WHISPER_MODEL, then run `node --test cloud.test.mjs`. It exercises real recognition with a local writing-service fixture. Merchant-connected and production-inference tests require the services above.

In 1.5, the same private writing service also handles authenticated POST /v1/edits when the user explicitly enables hosted editing. Configure LLM_BASE_URL and LLM_MODEL on the merchant gateway and verify it in staging. The packaged preview uses Apple's available on-device writer for AI Edit.

## Gateway smoke check

Use **Preferences → Backend connection → Check backend** in a gateway-connected
build, or request GET /healthz on the HTTPS origin. It shows gateway reachability,
configured billing mode, and whether speech and writing are configured. It does
not contact providers, expose credentials or paths, or imply a payment or
inference call will succeed. Use Test Mode for external billing validation.

Run node --test health.test.mjs from Billing to start the real gateway on
loopback with temporary SQLite and disposable local test keys. It makes no
merchant calls.
