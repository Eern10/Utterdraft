# SkillType iPhone Private Live AI Pilot

This is separate from MCP connector setup inside Claude, ChatGPT, or Gemini. This gateway lets SkillType submit a manually entered text prompt to a configured model API. It does not access chat history, saved notes, microphones or transcripts. It is for one owner's test device, not a customer login system.

1. Run `node --test gateway.test.mjs` with Node.js 22+.
2. Configure the following **server-side** secrets; do not enter provider keys in the phone or commit them. Use the official providers' API consoles, not existing consumer chat logins.
   - `SKILLTYPE_PAIRING_TOKEN`: generate 32 cryptographically random bytes encoded as 64 hexadecimal characters (for example, in a trusted local terminal with `openssl rand -hex 32`). Keep it private. Rotate it to revoke existing phone pairing.
   - Claude: `ANTHROPIC_API_KEY`, `ANTHROPIC_MODEL`.
   - OpenAI: `OPENAI_API_KEY`, `OPENAI_MODEL` for the Responses API.
   - Gemini: `GEMINI_API_KEY`, `GEMINI_MODEL` for generateContent (model identifier, without `models/`).
   - Set only the providers you intend to enable. Set separate spend limits on your provider accounts when available; consumer subscriptions do not automatically cover model API calls.
3. Start `node gateway.mjs`. By default it listens on `127.0.0.1:8789`. Run the gateway behind an HTTPS reverse proxy with a trusted certificate; configure `PORT` and `SKILLTYPE_BIND_HOST` only if required by private hosting ingress. Do not expose the plaintext origin. Disable request and response body logging in the ingress and keep secrets in your host's secret manager. One gateway process uses a fixed-window limit of 12 calls per hour and two concurrent requests; restarts reset the counter. It is not a billing cap. This implementation has no multi-user auth and should not be shipped to public customers as-is.
4. In SkillType, open **Tools → AI Connectors → Live AI pilot**. Enter your exact HTTPS gateway origin and SkillType pairing code once. The code is saved to the device Keychain; the app never asks for provider keys. Tap **Use a sample prompt**, select a configured provider, and confirm **Send prompt**. A returned model reply verifies the live path; saving pairing by itself does not.
5. If testing more than one provider, check each separately. Use only synthetic text in the first live test.

API references: [Claude Messages](https://platform.claude.com/docs/en/api/messages), [OpenAI Responses](https://platform.openai.com/docs/api-reference/responses), [Gemini generateContent](https://ai.google.dev/api/generate-content).

## Render Free pilot

1. Sign into Render, link only the private `Eern10/skilltype` repo, and select **New → Blueprint**. Choose `ios-mvp` and Blueprint path `iOS/LiveAI/render.yaml`.
2. Confirm the preview lists only one **Free** web service, no database, and no automatic deployment. If Render requires billing or offers paid resources, stop instead of accepting them.
3. Enter your own randomly generated 64-character hex pairing code into `SKILLTYPE_PAIRING_TOKEN` in Render's setup. Don't share the code and don't use an API key as the pairing code.
4. Verify the service first: `GET /healthz` should return only `{"ok":true}`. A POST to `/v1/ai/generate` without the code should return 401. This works without provider keys.
5. In Render's **Environment**, set only `ANTHROPIC_API_KEY` and your permitted `ANTHROPIC_MODEL` for the first live test, then redeploy. Provider charges are separate from hosting. If the service has been idle, open its `/healthz` page and wait for a response before sending a sample from the iPhone.
