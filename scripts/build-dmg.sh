#!/bin/zsh
set -euo pipefail
ROOT="${0:A:h:h}"
cd "$ROOT"
zsh scripts/build-app.sh
APP="$(tail -1 build/native-app-builds.txt)"
STAMP="$(date +%Y%m%d-%H%M%S)"
STAGE="$ROOT/build/dmg-$STAMP"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/RadminVPN.app"
ln -s /Applications "$STAGE/Applications"
codesign --verify --deep --strict "$STAGE/RadminVPN.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
DEST="$ROOT/dist/RadminVPN-$VERSION-$STAMP.dmg"
# A writable image first: the Finder's layout is stored inside the volume.
DRAFT="$ROOT/build/dmg-$STAMP-draft.dmg"
hdiutil create -quiet -volname 'RadminVPN' -srcfolder "$STAGE" -fs HFS+ -format UDRW "$DRAFT"
VOLUME="$(hdiutil attach -nobrowse -noautoopen "$DRAFT" | sed -n 's|.*\(/Volumes/.*\)|\1|p')"
[[ -d "$VOLUME" ]] || { print -u2 'The draft image did not mount'; exit 1; }
trap '[[ -d "$VOLUME" ]] && hdiutil detach -quiet -force "$VOLUME"' EXIT
swift scripts/make-dmg-window.swift "$VOLUME"
rm -rf "$VOLUME/.fseventsd" "$VOLUME/.Trashes"
sync
hdiutil detach -quiet "$VOLUME"
trap - EXIT
hdiutil convert -quiet "$DRAFT" -format UDZO -o "$DEST"
rm "$DRAFT"
# Only a copy of the application and a link; the link itself is removed, not its target.
rm -rf "$STAGE"
hdiutil verify "$DEST"
print -r -- "$DEST" >> build/native-dmg-builds.txt
print -r -- "Built installer image: $DEST"
