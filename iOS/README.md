# UtterDraft for iPhone

[**See the iPhone demo**](https://github.com/Eern10/Eern10/blob/main/SKILLTYPE.md#iphone-demo) for Simulator screenshots of Home and Dictation.

Independent iOS target in the same repository. This prototype does not change the Mac app or enable the existing Node gateway. It records short snippets, requires Apple on-device speech recognition, and lets the user edit, copy, or share the result. Languages are selectable; mixed-language recognition and language availability must be tested on an iPhone. Completed transcripts and manually saved edits appear in local History and can be deleted; device backups may include them. There is no billing.

The checked-in Xcode project also embeds the UtterDraft typing keyboard (iOS 17+). In iPhone Settings → General → Keyboard → Keyboards → Add New Keyboard, choose UtterDraft, then switch to it using the globe key in a text field. The keyboard does not request Full Access, record audio, or access transcript history. Record and transcribe in the app; use Copy or Share to move the result. The optional XcodeGen file does not describe the keyboard target.

Open the checked-in `SkillTypePhone.xcodeproj` in full Xcode. The optional XcodeGen spec remains a fallback; it is not required. For device signing, select your Apple Developer team and confirm the bundle identifier is available. Run on a physical iPhone before archiving. If the simulator’s on-device speech service disconnects, verify capture with Play recording, then test transcription on the physical device. Verify keyboard switching and typing in a regular text field. Check permission denial, airplane mode, each language, cancellation, backgrounding, transcript editing, copy/share, and VoiceOver.

Release gates: confirm App Store Connect account access, add the production icon and listing metadata, publish a privacy policy, complete App Privacy and age rating, use TestFlight, then submit for App Review. If Pro features are sold within the app, evaluate StoreKit under Apple’s guidelines; don’t ship the Mac Razorpay or QR preview here.
