#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
frameworks="$(xcode-select -p)/Library/Developer/Frameworks"
if [[ -d "$frameworks/Testing.framework" ]]; then
    exec swift test --disable-xctest -Xswiftc "-F$frameworks" -Xlinker "-F$frameworks" -Xlinker -rpath -Xlinker "$frameworks" -Xlinker -rpath -Xlinker "$(dirname "$frameworks")/usr/lib" "$@"
fi
exec swift test "$@"
