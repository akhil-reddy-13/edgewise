#!/bin/bash
# ./build.sh            build build/Edgewise.app
# ./build.sh --install  …and copy it to ~/Applications
set -euo pipefail
cd "$(dirname "$0")"
APP=build/Edgewise.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macosx14.0" Sources/*.swift -o "$APP/Contents/MacOS/Edgewise"
cp Resources/Info.plist "$APP/Contents/"
[[ -f Resources/AppIcon.icns ]] && cp Resources/AppIcon.icns "$APP/Contents/Resources/"
# A real identity keeps the Accessibility permission across rebuilds; ad-hoc loses it every time.
ID=$(security find-identity -v -p codesigning | awk '/Apple Development|Developer ID/{print $2; exit}')
codesign --force --sign "${ID:--}" "$APP"
echo "built $APP"
if [[ " $* " == *" --install "* ]]; then
  mkdir -p ~/Applications; rm -rf ~/Applications/Edgewise.app; cp -R "$APP" ~/Applications/
  echo "installed ~/Applications/Edgewise.app"
fi
