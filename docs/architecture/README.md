# UtterDraft architecture

Three native apps, each with its own speech engine and local storage. **Green** means the pictured component is implemented in source. **White** means the capability is not built, not live, or still needs verification, as labeled. A green setup screen does not imply a live integration. Each diagram shows the data flow, the tech stack, deployment readiness, and security and privacy. Green safeguards describe specific behavior, not a completed security audit.

- [macOS](#macos)
- [iPhone](#iphone)
- [Android](#android)

## macOS

**Stack:** SwiftUI, AppKit, whisper.cpp, CMake, Python, LangGraph, Ollama and Qwen. **Next:** public Mac signing/notarization, production backend deployment and release security review.

![macOS architecture: local Whisper dictation, Studio review, local AI review, and pending production work](macos.svg)

[Mac source](../../Sources) · [Local AI review guide](../transcript-review.md). The AI review runs after transcription using approved Dictionary terms, not audio or History. The user chooses whether to apply a suggestion.

## iPhone

**Stack:** Swift, SwiftUI, AVFoundation, Apple Speech, UIKit and Xcode. **Next:** physical-device checks, TestFlight/App Store distribution, live gateway verification and release privacy review.

![iPhone architecture: record, play, transcribe, and reuse; pending physical-device and integration validation](ios.svg)

[iPhone source](https://github.com/Eern10/UtterDraft/tree/ios-mvp/iOS/Sources) · [iPhone project guide](https://github.com/Eern10/UtterDraft/tree/ios-mvp/iOS). The embedded keyboard is for typing. Meet and Teams shortcuts open a meeting link; they do not capture the meeting.

## Android

**Stack:** Kotlin, native Android SDK, SpeechRecognizer, SharedPreferences, Gradle and JDK 17. **Next:** phone speech-pack tests, release signing and Google Play readiness, and release security review.

![Android architecture: on-device recognition, local history and tool libraries, pending phone and integration work](android.svg)

[Android source](https://github.com/Eern10/UtterDraft/tree/android-mvp/Android/app/src/main) · [Android project guide](https://github.com/Eern10/UtterDraft/tree/android-mvp/Android). Offline speech depends on the phone and installed language pack. The app has no online recognition fallback.
