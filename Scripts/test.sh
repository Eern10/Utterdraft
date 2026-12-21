#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
application="${1:-$project/build/SkillType.app}"
[[ -d "$application" ]] || { echo "Supply the path to SkillType.app" >&2; exit 2; }
application="$(cd "$application" && pwd)"
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
/usr/bin/say -v Samantha -o "$temp/spoken.aiff" 'Please send the revised project notes before Friday morning.'
/usr/bin/say -v Samantha -o "$temp/command.aiff" "Insert my signature."
/usr/bin/afconvert -f m4af -d aac "$temp/spoken.aiff" "$temp/spoken.m4a"
python3 - "$temp/silence.wav" <<'PY'
import sys, wave, math, struct, pathlib
with wave.open(sys.argv[1], 'wb') as f:
    f.setparams((1, 2, 16000, 0, 'NONE', 'not compressed'))
    f.writeframes(bytes(32000))
with wave.open(str(pathlib.Path(sys.argv[1]).with_name('hum.wav')), 'wb') as f:
    f.setparams((1, 2, 16000, 0, 'NONE', 'not compressed'))
    f.writeframes(b''.join(struct.pack('<h', int(1200 * math.sin(2 * math.pi * 82 * i / 16000)))
                           for i in range(64000)))
PY
echo 'invalid audio fixture' > "$temp/broken.mp3"
xcrun swiftc -swift-version 5 -parse-as-library "$project/Sources/"{Library,Writing,TranscriptReviewAgent}.swift "$project/Tests/TranscriptReviewAgentTests.swift" -o "$temp/review-tests"
"$temp/review-tests"
app_sources=()
for source in "$project"/Sources/*.swift; do
    [[ "${source##*/}" == Main.swift ]] || app_sources+=("$source")
done
xcrun swiftc -swift-version 5 -parse-as-library "${app_sources[@]}" "$project/Tests/Integration.swift" -o "$temp/tests"
/usr/bin/sandbox-exec -p '(version 1)(allow default)(deny network*)' "$temp/tests" "$application" "$temp"
