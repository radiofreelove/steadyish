#!/usr/bin/env bash
# Runs iOS tests on one simulator, on a Mac with Xcode 26:
#
#   tool/ios_test.sh "iPhone 17"                                 every test
#   tool/ios_test.sh "iPad Pro 13-inch (M5)" SteadyishUITests    one bundle
#
# To draw the app in a 320 x 568 window, set
# TEST_RUNNER_STEADYISH_TEST_WINDOW=320x568.
set -euo pipefail
cd "$(dirname "$0")/.."

device="$1"
shift
only=()
for test in "$@"; do only+=("-only-testing:$test"); done

# The newest simulator with this name, or a new one.
simulator="$(xcrun simctl list devices available --json | python3 -c '
import json, sys
runtimes = json.load(sys.stdin)["devices"]
found = [d["udid"] for name in sorted(runtimes) if "iOS-26" in name
         for d in runtimes[name] if d["name"] == sys.argv[1]]
print(found[-1] if found else "")
' "$device")"
if [ -z "$simulator" ]; then simulator="$(xcrun simctl create "$device" "$device")"; fi
echo "$device is $simulator"
xcrun simctl bootstatus "$simulator" -b > /dev/null
xcrun simctl status_bar "$simulator" override --time 9:41 --batteryState charged \
  --batteryLevel 100 --cellularMode active --cellularBars 4 --wifiBars 3

name="$(date +%H%M%S)-$(tr -cs 'A-Za-z0-9' '-' <<<"$device" | sed 's/-*$//')"
results="build/ios-results/$name.xcresult"
log="build/ios-results/$name.log"
mkdir -p build/ios-results
status=0
xcodebuild test \
  -project ios/Steadyish.xcodeproj \
  -scheme Steadyish \
  -destination "platform=iOS Simulator,id=$simulator" \
  -derivedDataPath build/ios \
  -resultBundlePath "$results" \
  -parallel-testing-enabled NO \
  -collect-test-diagnostics never \
  ${only[@]+"${only[@]}"} \
  COMPILER_INDEX_STORE_ENABLE=NO > "$log" 2>&1 || status=$?

python3 tool/ios_report.py "$results" "$log" build/ios-pictures
exit "$status"
