#!/bin/sh
# Runs the core tests with the Command Line Tools' Testing framework (no Xcode needed).
set -eu
cd "$(dirname "$0")/../app"
F=/Library/Developer/CommandLineTools/Library/Developer
swift test -Xswiftc -F$F/Frameworks -Xlinker -rpath -Xlinker $F/Frameworks -Xlinker -rpath -Xlinker $F/usr/lib -Xlinker -F$F/Frameworks "$@"
