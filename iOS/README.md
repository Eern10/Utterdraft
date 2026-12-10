# SkillType for iPhone

Independent iOS target in the same repository. This prototype does not change the Mac app or enable the existing Node gateway. It records short snippets, requires Apple on-device speech recognition, and lets the user edit, copy, or share the result. Languages are selectable; mixed-language recognition and language availability must be tested on an iPhone. It does not implement a keyboard, billing, or persistent history.

Open the checked-in `SkillTypePhone.xcodeproj` in full Xcode. The optional XcodeGen spec remains a fallback; it is not required. For device signing, select your Apple Developer team and confirm the bundle identifier is available. Run on a physical iPhone before archiving. Check permission denial, airplane mode, each language, cancellation, backgrounding, transcript editing, copy/share, and VoiceOver.

Release gates: confirm App Store Connect account access, add the production icon and listing metadata, publish a privacy policy, complete App Privacy and age rating, use TestFlight, then submit for App Review. If Pro features are sold within the app, evaluate StoreKit under Apple’s guidelines; don’t ship the Mac Razorpay or QR preview here.
