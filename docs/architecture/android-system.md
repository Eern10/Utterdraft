# UtterDraft Android system architecture

![Android source-level system diagram](android-system.svg)

## How the data moves

| Step | Component | Data and behavior |
| --- | --- | --- |
| 1. MainActivity → Dictation page | Kotlin · native Android Views | Routes pages, locale choice, and mic permission. |
| 2. Start → SpeechRecognizer | Android SDK · on-device recognizer | RecognizerIntent carries locale and offline preference. |
| 3. RecognitionListener → transcript | Android callbacks · final result or error | Reads final text; no raw audio file saved by the app. |
| 4. Transcript → editor → History | MainActivity · native views | Edit, copy, or open/delete saved transcripts. |

Green means implemented in source. The white panel separates current release gates and unfinished integrations from the working local path.

[Android app source](https://github.com/Eern10/Utterdraft/blob/android-mvp/Android/app/src/main/java/com/eern10/skilltype/android/MainActivity.kt) · [Manifest and Gradle project](https://github.com/Eern10/Utterdraft/tree/android-mvp/Android/app) · [Platform overview](README.md)
