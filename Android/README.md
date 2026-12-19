# SkillType for Android

A separate native Kotlin Android project. The Mac app and iPhone branch are not changed by this port.

First slice: SkillType Home, persistent light/dark toggle, in-app on-device dictation, copy, and local transcript history (up to 30 entries). Android 12 or later is required, and the phone must provide an on-device speech recognition service for its chosen language. This build does not fall back to an online recognizer or retain microphone audio.

## Build and test

Open this Android directory in Android Studio with JDK 17 and Android SDK Platform 36. With Gradle 8.13 installed, run from this directory:

    gradle :app:assembleDebug

The debug APK is under app/build/outputs/apk/debug. Install to your own test phone from Android Studio or use ADB. A Google Play release is not required for private device testing.

Smoke test: deny microphone permission; permit it and start/stop a short dictation; copy a transcript; save, restart and confirm History persists; switch light/dark and restart; leave the app while dictation is active and confirm it stops. Also check an Android device without offline recognition.

Not yet ported: recording playback/retry, keyboard, Meetings, Notetaker, writing tools, or launch animation. APK and real-device verification are pending.
