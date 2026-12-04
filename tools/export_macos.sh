#!/bin/zsh
# Export the macOS build, notarize it with Apple and staple the ticket, so the
# DMG opens on any Mac without a Gatekeeper warning.
#
# One-time setup: store an App Store Connect login in the keychain under the
# profile name below (it asks for an app-specific password from
# account.apple.com):
#   xcrun notarytool store-credentials dailysudoku-notary --apple-id <you> --team-id 88EQ9KVLU5
#
# Usage: tools/export_macos.sh            (from the sudoku folder or anywhere)
#        NOTARY_PROFILE=other tools/export_macos.sh
set -euo pipefail

PROFILE="${NOTARY_PROFILE:-dailysudoku-notary}"
PROJECT="${0:A:h:h}"
DMG="${PROJECT:h}/build/DailySudoku.dmg"

echo "Exporting $DMG"
godot --headless --path "$PROJECT" --export-release "macOS" "$DMG"
codesign --verify --strict "$DMG"

echo "Submitting to Apple's notary service (profile $PROFILE); this takes a few minutes"
out=$(xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait --output-format plist)
id=$(print -r -- "$out" | plutil -extract id raw -)
notary_status=$(print -r -- "$out" | plutil -extract status raw -)
if [[ "$notary_status" != "Accepted" ]]; then
	echo "Notarization $notary_status (submission $id). Apple's log:" >&2
	xcrun notarytool log "$id" --keychain-profile "$PROFILE" >&2
	exit 1
fi

xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"
spctl --assess --type open --context context:primary-signature -v "$DMG"
echo "Notarized and stapled: $DMG"
