#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
app="${1:?Supply the built SkillType.app path}"
temp="$(mktemp -d)"
server_pid=''
cleanup() {
    if [[ -n "$server_pid" ]]; then kill "$server_pid" 2>/dev/null || true; fi
    rm -rf "$temp"
}
trap cleanup EXIT
say -v Samantha -o "$temp/speech.aiff" 'Please send the revised project notes before Friday morning.'
afconvert -f WAVE -d LEI16@16000 -c 1 "$temp/speech.aiff" "$temp/speech.wav"
export WHISPER_CLI="$app/Contents/Helpers/whisper-cli"
export WHISPER_MODEL="$app/Contents/Resources/ggml-base-q5_1.bin"
node "$project/Tests/live-gateway.mjs" "$temp/port" &
server_pid=$!
xcrun swiftc -swift-version 5 -D SKILLTYPE_STREAM_TEST -parse-as-library "$project"/Sources/{LiveSpeech,Cloud,Library,Engine,Billing}.swift "$project/Tests/LiveClient.swift" -o "$temp/test"
"$temp/test" "http://127.0.0.1:$(cat "$temp/port")" "$temp/speech.wav"
