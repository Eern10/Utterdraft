# UtterDraft macOS system architecture

![Module-level Mac architecture](macos-system.svg)

This is the implementation view, not the screen-by-screen user journey. Green boxes are implemented in source. The white network box identifies a route that has code but is not a verified production deployment.

| Boundary | Concrete components | What crosses it |
| --- | --- | --- |
| Native shell → Studio | [AppDelegate](../../Sources/Main.swift), [Desktop hotkey](../../Sources/Desktop.swift), [Studio](../../Sources/Studio.swift) | Capture action and, for external insertion, the focused target. |
| Studio → speech helper | [Studio](../../Sources/Studio.swift), [LocalEngine](../../Sources/Engine.swift), whisper.cpp | Local audio path and language; helper returns recognized text. The optional speech gate is mode-dependent. |
| Raw text → draft | [WritingTools](../../Sources/Writing.swift), [VocabularyStore](../../Sources/Memory.swift), [Draft Library](../../Sources/Library.swift) | Raw and editable text, optional spelling rules, and draft metadata. Vocabulary uses SQLite; draft records use local JSON files. Successful recognition normally removes source audio after the draft is saved. |
| Draft → optional AI review | [Swift adapter](../../Sources/TranscriptReviewAgent.swift), [LangGraph/Python](../../ReviewAgent), local Ollama/Qwen | Transcript and approved Dictionary matches go in. A checked suggestion comes back for the user to accept. No audio or History crosses this path. |
| Draft → target app | [Desktop integration](../../Sources/Desktop.swift) | Insert only after checking the saved target. If the target changed, the draft is still available locally. |
| App → optional network | [CloudRoute](../../Sources/Cloud.swift), [LiveSpeech](../../Sources/LiveSpeech.swift) | Separate opt-in network path. It is not part of the local Whisper or local AI review flow. Production hosting is not verified. |

[Mac overview](README.md#macos) · [Local AI configuration](../transcript-review.md)
