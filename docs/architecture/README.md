# UtterDraft architecture

Three native apps, each with its own speech engine and local storage. **Green** means the pictured component is implemented in source. **White** means the capability is not built, not live, or still needs verification, as labeled. A green setup screen does not imply a live integration. Each diagram shows the full user journey, including where data stays, what happens when something fails, and which steps are optional. It also shows the tech stack, deployment readiness, and security and privacy. White sidebar notes call out specific pending or unverified work. Green safeguards describe specific behavior, not a completed security audit.

- [macOS system architecture](macos-system.md) · [Overview](#macos)
- [iPhone system architecture](ios-system.md) · [Overview](#iphone)
- [Android system architecture](android-system.md) · [Overview](#android)

## macOS

**[Open the source-level Mac architecture →](macos-system.md)** See the native modules, speech subprocess, on-disk stores, local AI review and hosted boundary in one diagram.

**Workflow:** Capture → local Whisper transcript → optional Dictionary-assisted AI review in Studio → approve or keep the original → copy or save to History. Hotkey dictation checks the target before pasting and saves the draft if focus changes.

**Stack:** SwiftUI, AppKit, whisper.cpp, CMake, Python, LangGraph, Ollama and Qwen. **Next:** public Mac signing/notarization, production backend deployment and release security review.

![macOS architecture: local Whisper dictation, Studio review, local AI review, and pending production work](macos.svg)

[Mac source](../../Sources) · [Local AI review guide](../transcript-review.md). The AI review runs after transcription using approved Dictionary terms, not audio or History. The user chooses whether to apply a suggestion.

## iPhone

**[Open the source-level iPhone architecture →](ios-system.md)**

**Workflow:** Choose a language → allow mic access → record → stop and play back → transcribe on device → edit, save, copy or share. If transcription fails, the recording stays available for retry.

**Stack:** Swift, SwiftUI, AVFoundation, Apple Speech, UIKit and Xcode. **Next:** physical-device checks, TestFlight/App Store distribution, live gateway verification and release privacy review.

![iPhone architecture: record, play, transcribe, and reuse; pending physical-device and integration validation](ios.svg)

[iPhone source](https://github.com/Eern10/UtterDraft/tree/ios-mvp/iOS/Sources) · [iPhone project guide](https://github.com/Eern10/UtterDraft/tree/ios-mvp/iOS). The embedded keyboard is for typing. Meet and Teams shortcuts open a meeting link; they do not capture the meeting.

## Android

**[Open the source-level Android architecture →](android-system.md)**

**Workflow:** Choose an offline language → allow mic access → dictate on device → review and copy → revisit or delete a saved transcript. Each tool keeps its own list, and Back returns to the tab that opened it.

**Stack:** Kotlin, native Android SDK, SpeechRecognizer, SharedPreferences, Gradle and JDK 17. **Next:** phone speech-pack tests, release signing and Google Play readiness, and release security review.

![Android architecture: on-device recognition, local history and tool libraries, pending phone and integration work](android.svg)

[Android source](https://github.com/Eern10/UtterDraft/tree/android-mvp/Android/app/src/main) · [Android project guide](https://github.com/Eern10/UtterDraft/tree/android-mvp/Android). Offline speech depends on the phone and installed language pack. The app has no online recognition fallback.
