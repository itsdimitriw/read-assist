#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
archive="$PWD/dist/ReadAssist-$version-arm64.zip"
swift build -c release --arch arm64
bin_dir="$(swift build -c release --arch arm64 --show-bin-path)"
# Keep only an archive as the release artifact. A second persistent .app can be
# discovered by Launch Services and confuse permission approval for the installed app.
staging="$(mktemp -d "$PWD/.build/app-package.XXXXXX")"
trap 'rm -rf "$staging"' EXIT
app_dir="$staging/Read Assist.app"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources" "$PWD/dist/ReadAssist.iconset"
cp "$bin_dir/ReadAssist" "$app_dir/Contents/MacOS/ReadAssist"
cp Resources/Info.plist "$app_dir/Contents/Info.plist"
swift scripts/make-icon.swift "$PWD/dist/ReadAssist.iconset"
iconutil -c icns "$PWD/dist/ReadAssist.iconset" -o "$app_dir/Contents/Resources/ReadAssist.icns"
plutil -lint "$app_dir/Contents/Info.plist"
codesign --force --sign - "$app_dir"
codesign --verify --strict "$app_dir"
rm -f "$archive" "$archive.sha256"
ditto -c -k --sequesterRsrc --keepParent "$app_dir" "$archive"
(
    cd "$(dirname "$archive")"
    shasum -a 256 "$(basename "$archive")" > "$(basename "$archive").sha256"
)
printf 'Built: %s\n' "$archive"
printf 'Checksum: %s.sha256\n' "$archive"
