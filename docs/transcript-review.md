# Transcript Review on Mac

After recording, open **Studio → Transcript Review → Review with AI**. The on-device Apple Intelligence model suggests formatting only. If the model is unavailable, approved Dictionary substitutions still work. Review the suggested text before choosing **Use suggestion**. The original recognition remains available in Edit. Neither version is pasted or sent automatically.

To try one additional offline pass on short, suspicious Studio mic takes, enable **Retry short, unclear Studio takes once**. Long takes, imports, shortcut dictation, cloud sessions, and spoken commands do not use this path. A changed candidate is presented separately and can be copied; it does not replace the first transcript. Successful recordings keep the normal audio deletion policy.

Checks with synthetic text (no model or microphone required):

```sh
tmp=$(mktemp -d)
xcrun swiftc -swift-version 5 -parse-as-library Sources/Library.swift Sources/TranscriptReviewAgent.swift Tests/TranscriptReviewAgentTests.swift -o "$tmp/review-tests"
"$tmp/review-tests"
rm -r "$tmp"
```
