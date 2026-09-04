#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
archive="$PWD/dist/ReadAssist-$version-arm64.zip"
if [ ! -f "$archive" ]; then bash scripts/build-app.sh; fi
destination="/Applications/Read Assist.app"
if [ -e "$destination" ]; then
    installed_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$destination/Contents/Info.plist")"
    if [ "$installed_id" != "com.readassist.mac" ]; then
        printf 'An unrelated app exists at %s; refusing to replace it.\n' "$destination" >&2
        exit 1
    fi
    if pgrep -x ReadAssist >/dev/null; then
        printf 'Quit Read Assist from its menu-bar icon before reinstalling.\n' >&2
        exit 1
    fi
fi
mkdir -p .build
staging="$(mktemp -d "$PWD/.build/app-install.XXXXXX")"
trap 'rm -rf "$staging"' EXIT
ditto -x -k "$archive" "$staging"
app_dir="$staging/Read Assist.app"
package_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app_dir/Contents/Info.plist")"
if [ "$package_id" != "com.readassist.mac" ]; then
    printf 'Unexpected application identity in build archive.\n' >&2
    exit 1
fi
codesign --verify --strict "$app_dir"
mkdir -p /Applications
ditto "$app_dir" "$destination"
codesign --verify --strict "$destination"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$destination"
printf 'Installed: %s\n' "$destination"
