#!/usr/bin/env bash
# Builds the app the way readers get it and looks inside:
# no test switch, no foreign framework, and small.
#
# Pass a folder that holds Steadyish.app to check that one instead.
set -euo pipefail
cd "$(dirname "$0")/.."

products="${1:-}"
if [ -z "$products" ]; then
  mkdir -p build/ios-results
  log=build/ios-results/release.log
  if ! xcodebuild build \
    -project ios/Steadyish.xcodeproj -scheme Steadyish -configuration Release \
    -destination 'generic/platform=iOS' -derivedDataPath build/ios-release \
    COMPILER_INDEX_STORE_ENABLE=NO CODE_SIGNING_ALLOWED=NO > "$log" 2>&1; then
    grep -E 'error: |FAILED' "$log" || tail -n 40 "$log"
    exit 1
  fi
  products=build/ios-release/Build/Products/Release-iphoneos
fi
app="$products/Steadyish.app"

if grep -rq STEADYISH_TEST_ "$app"; then
  echo "A test switch is still in the release build:"
  grep -rl STEADYISH_TEST_ "$app"
  exit 1
fi
if [ -d "$app/Frameworks" ]; then
  echo "The app carries a framework it should not need:"
  ls "$app/Frameworks"
  exit 1
fi
kilobytes="$(du -sk "$app" | awk '{print $1}')"
echo "Release build: $kilobytes KB, no test switches, no added frameworks."
if [ "$kilobytes" -gt 8192 ]; then
  echo "That is over the 8 MB limit."
  exit 1
fi
