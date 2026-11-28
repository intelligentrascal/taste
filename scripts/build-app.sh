#!/bin/sh
# Builds build/Taste.app from the Swift package with the Command Line Tools alone (no Xcode project).
set -eu
set -o pipefail 2>/dev/null || true
here=$(cd "$(dirname "$0")/.." && pwd)
config=${CONFIG:-release}
cd "$here/app"
swift build -c "$config" --product Taste
bin=$(swift build -c "$config" --show-bin-path)/Taste
out="$here/build/Taste.app"
rm -rf "$out"
mkdir -p "$out/Contents/MacOS" "$out/Contents/Resources"
cp "$bin" "$out/Contents/MacOS/Taste"
cp "$here/app/Info.plist" "$out/Contents/Info.plist"
cp -R "$here/app/Resources/ui" "$out/Contents/Resources/ui"
cp "$here/extension/probe.js" "$out/Contents/Resources/probe.js"
cp "$here/docs/craft-vocabulary.md" "$out/Contents/Resources/craft-vocabulary.md"
sh "$here/scripts/package-addon.sh" chromium "$out/Contents/Resources/Save to Taste add-on"
sh "$here/scripts/package-addon.sh" firefox "$out/Contents/Resources/Save to Taste add-on for Firefox"
[ -f "$here/app/Resources/Taste.icns" ] && cp "$here/app/Resources/Taste.icns" "$out/Contents/Resources/Taste.icns"
# Ad-hoc signature only, so the bundle launches on this Mac; no signing identity is used.
codesign --force --sign - "$out" >/dev/null 2>&1 || true
echo "$out"
