# From pilot to paid download

**Current delivery:** a locally signed Apple silicon Mac app, a drag-to-Applications disk image, and rebuildable source. The seller controls pricing and distribution. The shipped build simulates billing. The connected build uses Razorpay subscriptions and verifies signed entitlements.

1. **Decide on the customer-facing name.** An existing software company operates as Skilltype. The requested name remains on the MVP. Resolve brand, domain, and naming availability before investing in public listings. [Existing company](https://www.skilltype.com/)
2. **Test the actual first-use journey.** On a separate Apple silicon Mac, install the app from the disk image. Try the sample before granting permissions. Then test microphone approval and denial, hold and toggle modes, and insertion into TextEdit, a browser compose field, and the buyer’s primary app. Try a changed cursor, an unsupported field, and disabled Accessibility access. Confirm the draft is available and the clipboard intact. Include macOS 14 if advertising that minimum. Confirm a real user can get from install to a usable message unaided.
3. **Produce the public installer with the seller’s credentials.** On the release Mac, install the company’s Developer ID Application certificate and configure a notarytool Keychain profile. Run the command below from the source directory with the actual identity and profile names. It signs the helper and app using the hardened runtime, signs the disk image, submits that image to Apple, and staples the ticket. A credentialed public release was not performed for this pilot. Check the downloaded release under normal Gatekeeper settings on a separate Mac. [Apple notarization guidance](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
4. **Connect billing.** Deploy the merchant backend on HTTPS, configure three monthly Razorpay plans, register the signed webhook, configure the app’s verification key, and complete a test-mode mandate and renewal before selecting live mode. Verify refund and cancellation handling. [Billing setup](Billing/README.md)

```sh
SKILLTYPE_SIGN_IDENTITY="Developer ID Application: Your company (TEAMID)" \
SKILLTYPE_NOTARY_PROFILE="your-keychain-profile" \
./Scripts/package.sh ./build/SkillType-public.dmg
```

**Suggested listing copy:** “Dictate into supported Mac apps, expand your saved replies by voice, and keep your recordings on your Mac. SkillType includes offline transcription, editable originals, an English light-cleanup option, and searchable local history. Requires an Apple silicon Mac with macOS 14 or later.”

**Evidence for claims:** the automated suite exercises offline recognition, retry and recovery, local editing, snippet expansion, cleanup rules, and shortcut state transitions. Physical microphone performance, real third-party insertion, and relative speed or accuracy against Wispr require hands-on testing. The buyer pilot in the [research notes](RESEARCH.md) defines what to measure before claiming a competitive win.
