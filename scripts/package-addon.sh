#!/bin/sh
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
browser=$1
out=$2
case "$browser" in chromium|firefox) ;; *) echo 'Expected chromium or firefox' >&2; exit 2 ;; esac
mkdir -p "$out"
for name in manifest.json background.js probe.js icon-128.png; do
  cp "$here/extension/$name" "$out/$name"
done
if [ "$browser" = firefox ]; then
  plutil -replace background -json '{"scripts":["probe.js","background.js"]}' "$out/manifest.json"
  plutil -insert browser_specific_settings -json '{"gecko":{"id":"save-to-taste@taste.local","strict_min_version":"128.0"}}' "$out/manifest.json"
fi
