#!/usr/bin/env bash
# Archives the app, checks the archive and sends it to TestFlight.
#
# Runs only in the "ios-release" environment. Reads API_KEY (the text of the
# .p8 file), API_KEY_ID, API_ISSUER_ID, TEAM_ID and BUILD_NUMBER.
set -euo pipefail
cd "$(dirname "$0")/.."

for name in API_KEY API_KEY_ID API_ISSUER_ID TEAM_ID BUILD_NUMBER; do
  if [ -z "${!name:-}" ]; then
    echo "$name is not set. docs/app-store.md says where it comes from."
    exit 64
  fi
done

folder="$(mktemp -d)"
trap 'rm -rf "${folder:?}"' EXIT
(umask 077 && printf '%s\n' "$API_KEY" > "$folder/AuthKey.p8")
auth=(
  -allowProvisioningUpdates
  -authenticationKeyPath "$folder/AuthKey.p8"
  -authenticationKeyID "$API_KEY_ID"
  -authenticationKeyIssuerID "$API_ISSUER_ID"
)

xcodebuild archive \
  -project ios/Steadyish.xcodeproj -scheme Steadyish -configuration Release \
  -destination 'generic/platform=iOS' -archivePath "$folder/Steadyish.xcarchive" \
  DEVELOPMENT_TEAM="$TEAM_ID" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" "${auth[@]}"

./tool/ios_release_check.sh "$folder/Steadyish.xcarchive/Products/Applications"

cat > "$folder/options.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>$TEAM_ID</string>
</dict>
</plist>
PLIST
xcodebuild -exportArchive -archivePath "$folder/Steadyish.xcarchive" \
  -exportPath "$folder/export" -exportOptionsPlist "$folder/options.plist" "${auth[@]}"
echo "Build $BUILD_NUMBER is on its way to TestFlight."
