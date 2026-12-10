#!/bin/bash
# Build an offline Mac disk image. A public release is submitted to Apple only
# when the developer explicitly supplies a notary profile and Developer ID.
set -euo pipefail
project="$(cd "$(dirname "$0")/.." && pwd)"
destination="${1:-$project/build/SkillType.dmg}"
[[ "$destination" = *.dmg ]] || { echo "Choose a .dmg filename." >&2; exit 2; }
profile="${SKILLTYPE_NOTARY_PROFILE:-}"
identity="${SKILLTYPE_SIGN_IDENTITY:--}"
if [[ -n "$profile" && "$identity" == "-" ]]; then
    echo "A Developer ID Application identity is required for notarization." >&2; exit 2
fi
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/image"
"$project/Scripts/build.sh" "$stage/image/SkillType.app"
"$project/Scripts/test.sh" "$stage/image/SkillType.app"
ln -s /Applications "$stage/image/Applications"
hdiutil create -quiet -volname SkillType -srcfolder "$stage/image" -format UDZO "$stage/SkillType.dmg"
if [[ "$identity" != "-" ]]; then
    codesign --force --timestamp --sign "$identity" "$stage/SkillType.dmg"
fi
if [[ -n "$profile" ]]; then
    xcrun notarytool submit "$stage/SkillType.dmg" --keychain-profile "$profile" --wait
    xcrun stapler staple "$stage/SkillType.dmg"
    xcrun stapler validate "$stage/SkillType.dmg"
fi
hdiutil verify "$stage/SkillType.dmg"
mkdir -p "$(dirname "$destination")"
cp "$stage/SkillType.dmg" "$destination"
echo "Created $destination"
