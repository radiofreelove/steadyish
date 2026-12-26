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
mkdir -p "$folder/private_keys"
key_path="$folder/private_keys/AuthKey_${API_KEY_ID}.p8"
(umask 077 && printf '%s\n' "$API_KEY" > "$key_path")
auth=(
  -allowProvisioningUpdates
  -authenticationKeyPath "$key_path"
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
  <key>destination</key><string>export</string>
  <key>teamID</key><string>$TEAM_ID</string>
</dict>
</plist>
PLIST
xcodebuild -exportArchive -archivePath "$folder/Steadyish.xcarchive" \
  -exportPath "$folder/export" -exportOptionsPlist "$folder/options.plist" "${auth[@]}"

ipa_files=("$folder"/export/*.ipa)
if [ "${#ipa_files[@]}" -ne 1 ] || [ ! -f "${ipa_files[0]}" ]; then
  echo "Expected exactly one exported IPA in $folder/export."
  exit 1
fi

rm -rf build/release
mkdir -p build/release
ipa_name="$(basename "${ipa_files[0]}")"
ipa_path="$PWD/build/release/$ipa_name"
mv "${ipa_files[0]}" "$ipa_path"

(cd build/release && shasum -a 256 "$ipa_name" > ios-sha256sums.txt)

(
  cd "$folder"
  xcrun altool --upload-app \
    --type ios \
    --file "$ipa_path" \
    --apiKey "$API_KEY_ID" \
    --apiIssuer "$API_ISSUER_ID"
)
echo "Build $BUILD_NUMBER is on its way to TestFlight."
