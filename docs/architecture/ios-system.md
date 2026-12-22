# UtterDraft iPhone system architecture

![iPhone source-level system diagram](ios-system.svg)

## How the data moves

| Step | Component | Data and behavior |
| --- | --- | --- |
| 1. SkillTypeHome → DictationScreen | SwiftUI · Xcode iOS app target | Routes the user into the dictation screen. |
| 2. Dictation → AVAudioRecorder | AVFoundation · microphone permission | Writes a temporary WAV; playback uses AVAudioPlayer. |
| 3. WAV → SFSpeechURLRecognitionRequest | Apple Speech · requiresOnDeviceRecognition | Selected locale; Apple service returns recognized text. |
| 4. Transcript → editor → History | SwiftUI · TranscriptHistory | Edit or save the text; Copy or Share is user initiated. |

Green means implemented in source. The white panel separates current release gates and unfinished integrations from the working local path.

[iOS app source](https://github.com/Eern10/Utterdraft/blob/ios-mvp/iOS/Sources/SkillTypePhoneApp.swift) · [iOS project and keyboard](https://github.com/Eern10/Utterdraft/tree/ios-mvp/iOS) · [Live AI gateway scaffold](https://github.com/Eern10/Utterdraft/tree/ios-mvp/iOS/LiveAI) · [Platform overview](README.md)
