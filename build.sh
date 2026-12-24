#!/bin/bash
# ./build.sh            build build/Edgewise.app for this Mac
# ./build.sh --install  …and copy it to ~/Applications
# ./build.sh --dmg      universal, ad-hoc signed build/Edgewise.dmg for sharing
set -euo pipefail
cd "$(dirname "$0")"
DMG=0; [[ " $* " == *" --dmg "* ]] && DMG=1
APP=build/Edgewise.app; ARCHS=$(uname -m)
if [[ $DMG == 1 ]]; then APP=build/dmg/Edgewise.app; ARCHS="arm64 x86_64"; rm -rf build/dmg; fi
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

BINS=(); JOBS=()
for A in $ARCHS; do
  swiftc -O -swift-version 5 -target "$A-apple-macosx14.0" Sources/*.swift -o "build/Edgewise-$A" & JOBS+=($!)
  BINS+=("build/Edgewise-$A")
done
for J in "${JOBS[@]}"; do wait "$J"; done
lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/Edgewise"; rm "${BINS[@]}"
cp Resources/Info.plist "$APP/Contents/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

# Local builds use a real identity if there is one, so the Accessibility permission survives rebuilds.
# Shared builds are ad-hoc: a development certificate wouldn't satisfy Gatekeeper and carries your email.
ID=-
[[ $DMG == 0 ]] && ID=$(security find-identity -v -p codesigning | awk '/Apple Development|Developer ID/{print $2; exit}')
codesign --force --sign "${ID:--}" "$APP"
echo "built $APP"

if [[ $DMG == 1 ]]; then
  ln -s /Applications build/dmg/Applications
  cp Resources/FirstOpen.txt "build/dmg/Read me first.txt"
  hdiutil create -quiet -ov -volname Edgewise -srcfolder build/dmg -fs HFS+ -format UDZO build/Edgewise.dmg
  rm -rf build/dmg
  echo "built build/Edgewise.dmg"
fi
if [[ " $* " == *" --install "* ]]; then
  mkdir -p ~/Applications; rm -rf ~/Applications/Edgewise.app; cp -R "$APP" ~/Applications/
  echo "installed ~/Applications/Edgewise.app"
fi
