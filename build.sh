#!/bin/sh
# ./build.sh          Builds Nunchi.app into ~/Applications and leaves it for you to open.
#                     Signs with "Nunchi Local Signing" once scripts/make-signing-cert.sh has run, so the Camera
#                     and Accessibility grants survive rebuilds. Otherwise signs ad hoc, and every rebuild needs
#                     Accessibility re-ticked.
# ./build.sh release  Builds a universal (Apple silicon + Intel), ad-hoc signed dist/Nunchi-<version>.zip.
set -e
cd "$(dirname "$0")"

bundle() {  # binary, app path, signing identity
  rm -rf "$2"
  mkdir -p "$2/Contents/MacOS" "$2/Contents/Resources"
  cp "$1" "$2/Contents/MacOS/Nunchi"
  cp Info.plist "$2/Contents/"
  cp Resources/AppIcon.icns "$2/Contents/Resources/"
  codesign --force --sign "$3" "$2"
}

if [ "$1" = release ]; then
  VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Info.plist)
  swift build -c release --arch arm64 --arch x86_64
  mkdir -p dist
  bundle "$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Nunchi" dist/Nunchi.app -
  rm -f "dist/Nunchi-$VERSION.zip"
  ditto -c -k --keepParent dist/Nunchi.app "dist/Nunchi-$VERSION.zip"
  echo "dist/Nunchi-$VERSION.zip"
  exit 0
fi

swift build -c release
pkill -x Nunchi 2>/dev/null || true
ID=-
security find-certificate -c "Nunchi Local Signing" >/dev/null 2>&1 && ID="Nunchi Local Signing"
bundle .build/release/Nunchi "$HOME/Applications/Nunchi.app" "$ID"
echo "$HOME/Applications/Nunchi.app"
