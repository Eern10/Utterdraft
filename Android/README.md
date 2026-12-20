# UtterDraft for Android

A separate native Kotlin Android project. The macOS and iPhone projects are unchanged.

## Tech stack

![Kotlin](https://img.shields.io/badge/Kotlin-6538C8?style=flat-square&logo=kotlin&logoColor=white) ![Android SDK](https://img.shields.io/badge/Android%20SDK-146547?style=flat-square&logo=android&logoColor=white) ![Gradle](https://img.shields.io/badge/Gradle-164852?style=flat-square&logo=gradle&logoColor=white)

The app uses native Android Views, Android’s SpeechRecognizer for on-device dictation, and SharedPreferences for local history and tool entries. The build uses JDK 17.

## v0.2

The Android UI follows the iPhone design: a skippable UtterDraft launch animation, branded Home, corner sun/moon switch, and Home, History, Meetings and Tools tabs. It includes in-app on-device dictation, copying and local transcript history, saved local notes, a scratchpad, a text-only Dictionary and Snippets, appearance options, a whitespace transform preview, and saved-transcript counts.

Calendar sync, live meeting capture, the system keyboard, and recognition vocabulary integration are not implemented in this Android build. The phone must support on-device recognition for its selected language. There is no online recognizer fallback, and UtterDraft does not retain microphone audio.

## Build and test

Open this directory in Android Studio. Use JDK 17, Android SDK Platform 36 and Gradle 8.13. The target requires Android 12 or newer.

    gradle :app:assembleDebug

The debug APK is at app/build/outputs/apk/debug/app-debug.apk. This is for private testing, not Play Store release. Verify launch, all four tabs, theme persistence, and dictation with microphone permission denied and granted. Check copying and history persistence with a real transcript.
