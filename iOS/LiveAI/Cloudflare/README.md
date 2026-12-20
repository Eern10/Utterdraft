# Cloudflare Workers Free pilot

This deployment preserves the iPhone app's existing HTTP contract. No changes to the iPhone build are needed to switch hosts. The Worker does not retain prompt or response data. A SQLite Durable Object stores only an hourly request counter.

1. From this directory, run `npx wrangler@4 login`, select the intended Cloudflare account on Workers Free, then run `npx wrangler@4 deploy`. No GitHub app installation is needed.
2. Generate a private pairing code using `openssl rand -hex 32`. Enter it only in the app and in the hidden prompt for `npx wrangler@4 secret put SKILLTYPE_PAIRING_TOKEN`. Never commit the code.
3. Start with Gemini on a project confirmed to be on the Gemini API Free tier. Configure `GEMINI_API_KEY` as a Worker secret, and add `GEMINI_MODEL` as a variable for a model available on that project's free tier. Leave other providers unset unless intentionally configured. Do not use personal notes or recordings in the first test.
4. Verify GET /healthz, reject an unauthenticated POST to /v1/ai/generate, then use Tools → AI Connectors → Live AI pilot in SkillType with the Worker HTTPS origin and pairing code. Send only a synthetic prompt.
5. Run `node --test worker.test.mjs` with Node 24+ for the local contract and SQLite quota checks. The pilot permits up to 12 provider calls per UTC hour; this is a request limit, not a spending cap. Remove a provider's API secret to disable it.

Cloudflare: https://developers.cloudflare.com/workers/wrangler/
Gemini free-tier eligibility and data handling: https://ai.google.dev/gemini-api/docs/billing
