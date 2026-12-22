<img src="docs/showcase/skilltype-header.svg" alt="UtterDraft · From spoken thought to usable text" width="960" />

# UtterDraft

A native voice workspace for **recording, reviewing, and reusing speech**. This repository contains separate projects for Mac, iPhone, and Android.

**[View the architecture diagrams →](docs/architecture/README.md)** · Mac, iPhone, and Android: tech stack, data flow, deployment, and security status.

<img src="docs/showcase/skilltype-studio.svg" alt="Illustrated Studio workflow: recording waveform, transcript review, and a draft in History" width="960" />

*Product illustration with a sample transcript, not a screenshot.*

**Record → Review → Reuse.** Review the text before moving it into another app. On Mac, the insertion check avoids sending a draft into the wrong field if your focus changes.

<img src="docs/showcase/skilltype-platforms.svg" alt="Three native builds: macOS, iPhone, and Android" width="960" />

| Platform source | Project guide | Current scope |
| --- | --- | --- |
| [Mac app](https://github.com/Eern10/skilltype/tree/main/Sources) | [Build and usage guide](#use-the-three-modes) | Offline dictation, transcript history, phrase replacements, reviewed insertion |
| [iPhone app](https://github.com/Eern10/skilltype/tree/ios-mvp/iOS/Sources) | [iOS project guide](https://github.com/Eern10/skilltype/tree/ios-mvp/iOS) | Recording, playback, transcript review and sharing; typing keyboard |
| [Android app](https://github.com/Eern10/skilltype/tree/android-mvp/Android/app/src/main) | [Android project guide](https://github.com/Eern10/skilltype/tree/android-mvp/Android) | In-app dictation, local transcript history and saved tool entries |

## Design

The iPhone’s **Quiet Signal** redesign was developed with Figma. The Mac launch animation is an editable **Figma prototype concept**, not a shipped app update. [View the design notes and prototype source](docs/design/README.md).

## Tech stack

| Layer | Technologies | What they do |
| --- | --- | --- |
| Mac | ![macOS](https://img.shields.io/badge/macOS-233B37?style=flat-square&logo=apple&logoColor=white) ![Swift / SwiftUI](https://img.shields.io/badge/Swift%20%2F%20SwiftUI-B23E26?style=flat-square&logo=swift&logoColor=white) ![whisper.cpp](https://img.shields.io/badge/whisper.cpp-146547?style=flat-square) ![CMake](https://img.shields.io/badge/CMake-23568C?style=flat-square&logo=cmake&logoColor=white) | Native UI with AppKit integration; bundled Whisper Base model for local speech recognition. |
| Mac · Local AI review | ![Python](https://img.shields.io/badge/Python-306998?style=flat-square&logo=python&logoColor=white) ![LangGraph](https://img.shields.io/badge/LangGraph-146547?style=flat-square&logo=langgraph&logoColor=white) ![Ollama](https://img.shields.io/badge/Ollama-252525?style=flat-square&logo=ollama&logoColor=white) ![Qwen2.5 1.5B](https://img.shields.io/badge/Qwen2.5%201.5B-5941AE?style=flat-square&logo=qwen&logoColor=white) ![Dictionary RAG](https://img.shields.io/badge/Dictionary%20RAG-225C68?style=flat-square) | Python runs the LangGraph workflow. It retrieves relevant entries from the approved Dictionary (lexical RAG) and sends the transcript text to Qwen2.5 1.5B through local Ollama. |
| iPhone | ![iOS](https://img.shields.io/badge/iOS-233B37?style=flat-square&logo=apple&logoColor=white) ![Swift / SwiftUI](https://img.shields.io/badge/Swift%20%2F%20SwiftUI-B23E26?style=flat-square&logo=swift&logoColor=white) ![Xcode](https://img.shields.io/badge/Xcode-155EA6?style=flat-square&logo=xcode&logoColor=white) | AVFoundation for recording and playback; Apple Speech for on-device dictation; UIKit for the typing keyboard. |
| Android | ![Android SDK](https://img.shields.io/badge/Android%20SDK-146547?style=flat-square&logo=android&logoColor=white) ![Kotlin](https://img.shields.io/badge/Kotlin-6538C8?style=flat-square&logo=kotlin&logoColor=white) ![Gradle](https://img.shields.io/badge/Gradle-164852?style=flat-square&logo=gradle&logoColor=white) | Native Android Views and SpeechRecognizer; SharedPreferences for local storage. |
| Backend prototype | ![Node.js](https://img.shields.io/badge/Node.js-2D6533?style=flat-square&logo=nodedotjs&logoColor=white) ![SQLite](https://img.shields.io/badge/SQLite-155B83?style=flat-square&logo=sqlite&logoColor=white) | Optional speech and billing gateway in the source. This is not a claim of a live deployment or live payments. |

**After transcription:** Match approved Dictionary entries → run local model review → check the suggestion → preview it before applying. Audio and History are not sent to the model. This is a post-transcription feature on Mac, not a new speech recognizer or a custom-trained model. See [local setup and feature source](https://github.com/Eern10/skilltype/blob/feature/local-transcript-review/docs/transcript-review.md) in the current development branch.

**[See the iPhone demo](https://github.com/Eern10/Eern10/blob/main/SKILLTYPE.md#iphone-demo)** for Simulator screenshots of Home and Dictation.

**Release status:** Development builds. Mobile speech recognition depends on the device and installed language support. Meeting links and calendars do not imply live call recording.

---

## UtterDraft for Mac

UtterDraft turns speech into editable text on Apple silicon Macs running macOS 14 or later. The installer includes the multilingual speech model. Dictation, cleanup, phrase replacements, and history work offline.

## Use the three modes

- **Studio** records speech, shows a rolling preview and saves the complete transcript on Finish. Enable Accessibility for insertion into supported editors.
- **AI Edit** rewrites, summarizes, translates or formats pasted text. Control–Option–E captures an explicit selection in a supported editor. Review the preview, return to the same selection and press the same shortcut to apply it. The local writer requires an available Apple Intelligence model on macOS 26 or newer. A merchant-connected app also offers an explicit hosted edit option.
- **Agent Command** accepts a typed instruction or records one when you click Speak instruction. Choose History, a UTF-8 text file, or an authorized calendar. Search prepares a draft with source references. Approve and save writes it to History. A literal instruction such as `find: Friday` works offline without a writing model. Calendar search reads event titles for the next seven days and requires macOS permission.

Phrasebook stores shared and language-specific replacements on this Mac. Preferences controls hosted speech and whether the destination app name may accompany it. Use the installed UtterDraft app for all modes. Older running previews may own the dictation shortcut until quit.

## Plans and processing

Open **Plans** for Basic ₹99, Classic ₹199 or Standard ₹299 per month. The supplied build offers a local checkout preview. Select a tier and simulate success or failure without entering payment details. Existing history and the built-in sample remain accessible without a purchase. In a merchant-connected build, select a plan, authorize in the Razorpay browser widget and return to refresh. Save the recovery key in a password manager. An authorization covers up to 12 monthly charges.

Offline recognition is the default. During microphone dictation, the studio previews the most recent speech. Finish runs recognition across the full recording and saves the final transcript. Cancel retains the recording for an explicit retry. The configured build also supports an optional HTTPS speech route in Preferences. See [billing and cloud setup](Billing/README.md).

## First use

Open the disk image and drag UtterDraft into Applications. Quit the earlier Stilltype prototype before opening UtterDraft. The upgrade keeps its application identifier, preferences, and existing draft location. The app and installer in this delivery are locally signed pilot builds.

**Try it before giving microphone access.** Choose **File → Transcribe Sample**. The app transcribes an 11-second excerpt from John F. Kennedy’s inaugural address and saves a draft in History. You can edit, restore the original, copy the text, export a text file, or delete the draft.

**Dictate your own message.** Choose **Record** and allow microphone access. Speak after the indicator changes to **Recording**, then choose **Finish recording**. For another app, open **Preferences**, enable UtterDraft in macOS Accessibility settings, and place your cursor in a text field. Press **Option–Shift–Space** to start and press again to finish. Preferences also offers **Hold to talk**, which finishes when you release the shortcut. Another shortcut is available if your preferred combination is taken. A floating indicator shows capture and processing without taking keyboard focus.

**Choose how much editing to apply.** Original keeps the recognizer’s wording, with any personal phrase rules you added. Light cleanup removes isolated English filler sounds such as “um” and “uh” when English is selected. Open **Edit → Original recognition** within a transcript to compare or restore the raw result. Speech recognition itself can add punctuation or mishear words.

**Save a repeated reply.** In **Phrasebook**, enter a snippet name such as “my signature” and its full text. Line breaks are supported. Dictate the entire command “insert my signature.” Type an example into **Try your rules** to preview the result. A longer sentence merely mentioning a command will remain ordinary text. Personal spellings also live in Phrasebook.

**Recover or export.** History supports search. An unfinished draft with usable audio has a retry action. For a completed draft, use the export button next to Edit to save the edited text as UTF-8.

## Local data

Drafts are stored under `~/Library/Application Support/Stilltype/Drafts/` for compatibility with the first prototype. Successful recognition saves the transcript before removing its temporary recording. Failed recordings can remain for retry until you delete the draft. Imported source files stay where they were. Hosted mode sends the recording and writing context to the configured service. Offline mode never sends them. When inserting, it checks field identity, cursor and selection, and can read a neighboring character on either side for spacing. macOS controls microphone and Accessibility access.

## Development

Requirements are an Apple silicon Mac, Xcode Command Line Tools, CMake, and network access for the first build’s pinned dependencies. From this directory:

```sh
./Scripts/build.sh
./Scripts/test.sh ./build/SkillType.app
./Scripts/package.sh ./build/SkillType.dmg
```

The package script builds the application, runs the integration suite with network access denied during recognition, and creates a drag-to-Applications disk image. The suite uses a temporary library and synthesized speech, including a spoken snippet. It also tests the bundled human-speech sample. Set `SKILLTYPE_CACHE` to reuse a previous build cache. The upstream [whisper.cpp model and engine](https://github.com/ggml-org/whisper.cpp/tree/v1.9.6), [GGML weights](https://huggingface.co/ggerganov/whisper.cpp), and [sample recording](https://github.com/ggml-org/whisper.cpp/blob/v1.9.6/samples/jfk.wav) are bundled. Third-party license notices ship inside the app.

[Research and product decisions](RESEARCH.md) · [Commercial release handoff](RELEASE.md)