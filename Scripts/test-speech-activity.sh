#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
application="${1:-$project/build/SkillType.app}"
quality_model="${2:-}"
temp="$(mktemp -d)"
trap 'rm -rf "$temp"' EXIT
/usr/bin/say -v Samantha -o "$temp/spoken.aiff" 'David, check the network logs by five. If the gateway returns SIP four eighty, keep ticket two oh four open.'
/usr/bin/afconvert -f WAVE -d LEI16@16000 -c 1 "$temp/spoken.aiff" "$temp/spoken.wav"
python3 - "$temp" <<'PY'
import math, pathlib, random, struct, sys, wave

root = pathlib.Path(sys.argv[1])
with wave.open(str(root / 'spoken.wav'), 'rb') as stream:
    speech = struct.unpack('<' + 'h' * stream.getnframes(), stream.readframes(stream.getnframes()))
rng = random.Random(13)
fan, gust = [], 0.0
for i in range(max(8 * 16000, len(speech))):
    t = i / 16000
    gust = 0.91 * gust + 0.09 * rng.uniform(-1, 1)
    fan.append(int(1000 * math.sin(2 * math.pi * 82 * t)
                   + 550 * math.sin(2 * math.pi * 164 * t) + 700 * gust))

def write(name, samples):
    with wave.open(str(root / name), 'wb') as stream:
        stream.setparams((1, 2, 16000, len(samples), 'NONE', 'not compressed'))
        stream.writeframes(struct.pack('<' + 'h' * len(samples), *samples))

write('fan.wav', fan)
write('speech-fan.wav', [sample // 2 + fan[i] for i, sample in enumerate(speech)])
PY
xcrun swiftc -swift-version 5 -parse-as-library -O \
    "$project/Sources/"{Library,Engine,DictationNoiseReduction}.swift "$project/Tests/SpeechActivity.swift" -o "$temp/test"
profile='(version 1)(allow default)(deny network*)'
/usr/bin/sandbox-exec -p "$profile" "$temp/test" "$application" "$temp"
if [[ -n "$quality_model" ]]; then
    /usr/bin/sandbox-exec -p "$profile" "$temp/test" "$application" "$temp" "$quality_model"
fi
