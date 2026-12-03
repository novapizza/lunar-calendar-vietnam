#!/usr/bin/env bash
# Archives the iOS app and uploads it to App Store Connect, where it shows in TestFlight and can be
# sent for review. On a Mac with Xcode and XcodeGen, from anywhere in the repository:
#   apps/ios/scripts/release.sh
#
# TEAM_ID   the Apple Developer team (developer.apple.com → Account → Membership details); by
#           default DEVELOPMENT_TEAM in project.yml. Set it only to sign with another team.
# BUILD     the build number; by default the commit count of HEAD, which rises with every commit
#           (App Store Connect takes each build number once per version).
# VERSION   the version (X.Y.Z); by default MARKETING_VERSION in project.yml. The CI sets it from the tag.
# Signing and upload use the Apple ID signed in to Xcode (Xcode → Settings → Accounts), or an App
# Store Connect API key: ASC_KEY_PATH=…/AuthKey_XXXX.p8 ASC_KEY_ID=XXXX ASC_ISSUER_ID=<uuid>.
# PROFILE_APP, PROFILE_WIDGET  names of installed App Store provisioning profiles of the app and the
#           widget: sign manually with the Apple Distribution identity in the keychain instead of
#           automatically (the CI, .github/workflows/ios-release.yml, which has no Xcode account).
# MODE      upload (default) | export: the signed .ipa in build/release/, not uploaded |
#           check: a Release archive without signing (no team, no account), to see that it builds
#           and what goes into it.
set -euo pipefail
cd "$(dirname "$0")/.."
MODE=${MODE:-upload}
OUT=build/release
BUILD=${BUILD:-$(git rev-list --count HEAD)}
XCODEGEN=$(command -v xcodegen || echo /usr/local/bin/xcodegen)
ARCHIVE="$OUT/LichAm.xcarchive"
APP="$ARCHIVE/Products/Applications/LichAm.app"

rm -rf "$OUT" && mkdir -p "$OUT"
"$XCODEGEN" generate -q

# macOS's bash 3.2 treats an empty array as unset under set -u, hence the ${AUTH[@]+…} below.
AUTH=()
if [ -n "${ASC_KEY_PATH:-}" ]; then
  AUTH=(-authenticationKeyPath "$ASC_KEY_PATH" -authenticationKeyID "${ASC_KEY_ID:?}" -authenticationKeyIssuerID "${ASC_ISSUER_ID:?}")
fi
TEAM=()
[ -n "${TEAM_ID:-}" ] && TEAM=(DEVELOPMENT_TEAM="$TEAM_ID")
VERSION_SETTING=()
[ -n "${VERSION:-}" ] && VERSION_SETTING=(MARKETING_VERSION="$VERSION")

# Automatic signing (Xcode account or API key), or manual signing with the named profiles.
# Command-line settings reach every target, the LunarCore package's too, hence one profile specifier
# that expands per target: empty for the package, which takes no profile.
SIGN=(-allowProvisioningUpdates ${TEAM[@]+"${TEAM[@]}"} ${AUTH[@]+"${AUTH[@]}"})
EXPORT=(-allowProvisioningUpdates)
SIGNING_STYLE="<key>signingStyle</key><string>automatic</string>"
if [ -n "${PROFILE_APP:-}" ]; then
  : "${PROFILE_WIDGET:?PROFILE_WIDGET is needed with PROFILE_APP}"
  SIGN=(${TEAM[@]+"${TEAM[@]}"} CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=Apple Distribution"
        'PROVISIONING_PROFILE_SPECIFIER=$(LICHAM_PROFILE_$(TARGET_NAME))'
        "LICHAM_PROFILE_LichAm=$PROFILE_APP" "LICHAM_PROFILE_LichAmWidget=$PROFILE_WIDGET")
  EXPORT=()
  SIGNING_STYLE="<key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Apple Distribution</string>
  <key>provisioningProfiles</key>
  <dict>
    <key>com.coding4pizza.lunar</key><string>$PROFILE_APP</string>
    <key>com.coding4pizza.lunar.widget</key><string>$PROFILE_WIDGET</string>
  </dict>"
fi

archive() {
  xcodebuild archive -project LichAm.xcodeproj -scheme LichAm -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$ARCHIVE" CURRENT_PROJECT_VERSION="$BUILD" \
    ${VERSION_SETTING[@]+"${VERSION_SETTING[@]}"} "$@" -quiet
}

summary() {
  echo "version $(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Info.plist")" \
       "build $(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$APP/Info.plist")"
  echo "privacy manifests:"
  find "$APP" -name PrivacyInfo.xcprivacy | sed "s|^$APP|  LichAm.app|"
}

if [ "$MODE" = check ]; then
  archive CODE_SIGNING_ALLOWED=NO
  summary
  exit 0
fi

archive "${SIGN[@]}"
summary

DESTINATION=upload
[ "$MODE" = export ] && DESTINATION=export
cat > "$OUT/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>$DESTINATION</string>
  $SIGNING_STYLE
  ${TEAM_ID:+<key>teamID</key><string>$TEAM_ID</string>}
  <key>manageAppVersionAndBuildNumber</key><false/>
  <key>uploadSymbols</key><true/>
</dict>
</plist>
EOF
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT" \
  -exportOptionsPlist "$OUT/ExportOptions.plist" ${EXPORT[@]+"${EXPORT[@]}"} ${AUTH[@]+"${AUTH[@]}"}

if [ "$DESTINATION" = upload ]; then
  echo "Uploaded build $BUILD. It shows in App Store Connect → TestFlight once Apple has processed it."
else
  echo "Exported: $(ls "$OUT"/*.ipa)"
fi
