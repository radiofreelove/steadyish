#!/usr/bin/env bash
# Runs iOS tests on one simulator, on a Mac with Xcode 26:
#
#   tool/ios_test.sh "iPhone 17"                                 every test
#   tool/ios_test.sh "iPad Pro 13-inch (M5)" SteadyishUITests    one bundle
#   tool/ios_test.sh --build-for-testing                         compile test products
#   tool/ios_test.sh --test-without-building "iPhone 17" [tests] run compiled products
#
# To draw the app in a 320 x 568 window, set
# TEST_RUNNER_STEADYISH_TEST_WINDOW=320x568.
set -euo pipefail
cd "$(dirname "$0")/.."

mode="test"
case "${1:-}" in
  --build-for-testing)
    mode="build-for-testing"
    shift
    ;;
  --test-without-building)
    mode="test-without-building"
    shift
    ;;
esac

if [ "$mode" = "build-for-testing" ]; then
  mkdir -p build/ios-results
  log="build/ios-results/$(date +%H%M%S)-build.log"
  rm -f build/ios/Build/Products/*.xctestrun
  if ! xcodebuild build-for-testing \
    -project ios/Steadyish.xcodeproj \
    -scheme Steadyish \
    -destination "generic/platform=iOS Simulator" \
    -derivedDataPath build/ios \
    ARCHS="$(uname -m)" \
    ONLY_ACTIVE_ARCH=YES \
    COMPILER_INDEX_STORE_ENABLE=NO > "$log" 2>&1; then
    grep -E 'error: |warning: |FAILED' "$log" || tail -n 40 "$log"
    exit 1
  fi
  shopt -s nullglob
  xctestruns=(build/ios/Build/Products/*.xctestrun)
  if [ "${#xctestruns[@]}" -ne 1 ]; then
    echo "Expected one .xctestrun file in build/ios/Build/Products, found ${#xctestruns[@]}." >&2
    exit 1
  fi
  echo "Built test products: ${xctestruns[0]}"
  exit 0
fi

device="$1"
shift
only=()
for test in "$@"; do only+=("-only-testing:$test"); done

xctestrun=""
if [ "$mode" = "test-without-building" ]; then
  shopt -s nullglob
  xctestruns=(build/ios/Build/Products/*.xctestrun)
  if [ "${#xctestruns[@]}" -ne 1 ]; then
    echo "Expected one .xctestrun file in build/ios/Build/Products, found ${#xctestruns[@]}." >&2
    exit 1
  fi
  xctestrun="${xctestruns[0]}"
fi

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
if [ "$mode" = "test-without-building" ]; then
  xcodebuild test-without-building \
    -xctestrun "$xctestrun" \
    -destination "platform=iOS Simulator,id=$simulator" \
    -resultBundlePath "$results" \
    -parallel-testing-enabled NO \
    -collect-test-diagnostics never \
    ${only[@]+"${only[@]}"} > "$log" 2>&1 || status=$?
else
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
fi

python3 tool/ios_report.py "$results" "$log" build/ios-pictures
exit "$status"
