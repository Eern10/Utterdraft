# Architecture

SwiftUI/AppKit owns capture, local drafts, guarded AX insertion and subscription state. The bundled Whisper engine handles local recognition. The optional backend handles HTTPS batch recognition, WSS live speech, optional refinement and Razorpay. Version 1.4 reads complete PCM samples from the growing recovery WAV. It decodes recent windows for previews and the complete utterance for the final. Milestone 1 keeps these boundaries and separates insertion outcomes from draft persistence.



## Product modes

| Mode | User action | Result |
|---|---|---|
| Dictation | Start the recording shortcut, speak and finish | Local or opted-in cloud ASR, optional refinement, explicit snippets and insertion in the original verified field. Always preserve the raw transcript. |
| AI Edit | Invoke Edit on an explicit selection and pick Rewrite, Summarize, Translate or Format | Show a source/result preview. Apply only after user chooses Replace and the selection is still current. Restore or copy remains available. |
| Agent Command | Enter a distinct command screen and speak or type a task | Show a bounded plan, then execute approved operations through narrowly scoped connectors. Initial tools save a local draft and search an explicitly selected source. |

SkillType customers should be able to see when recording starts, which route handles their audio, and whether a draft was saved or inserted. A spoken sentence in Dictation and source text supplied to AI Edit stay within those modes. Agent commands are explicitly entered and external changes require approval for the actual action.

## Architecture and release order

```mermaid
flowchart LR
  D[Dictation] --> A[Native capture and local VAD]
  A --> L[Local whisper.cpp]
  A --> S[Opt-in streaming gateway]
  S --> C[Cloud ASR]
  L --> R[Transcript and optional refinement]
  C --> R
  R --> I[Local history and guarded insertion]
  E[AI Edit] --> P[Selection and preview]
  P --> I
  G[Agent Command] --> T[Plan and policy checks]
  T --> U[Approval and scoped tools]
```

Keep the Mac app and current billing service as the starting point. Isolate speech, editing and tool execution behind separate contracts. Route cloud requests through a merchant-controlled HTTPS or WSS gateway so provider credentials remain on the server. Store drafts, vocabulary and approved task memory on device. Consider opt-in sync after persistent IDs, data ownership and deletion are proven.

See [release plan and assessment](PLANS.md), [decision records](TECH_STACK_DECISIONS.md), [contracts](API_SPECIFICATION.md) and [acceptance gates](ROADMAP.md).

## Unified Mac pilot, version 1.5

Studio owns the capture lifecycle. Spoken command capture fills the instruction field locally and waits for Search. Dictation cannot invoke search or edit. Productivity.swift isolates model generation from CommandPlan. ProductivityViews.swift owns preview, selection and explicit approval UI. Desktop.swift verifies the original OS element, selection range and text before replacement. CalendarSource.swift exposes read-only title search in one chosen EventKit calendar. Memory.swift migrates local vocabulary. The installed app uses one bundle identity and the existing draft directory.
