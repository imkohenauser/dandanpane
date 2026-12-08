#!/bin/zsh
# Builds a release DMG of DanDanPane signed with the self-signed certificate.
#
#   scripts/release.sh            # version from MARKETING_VERSION in Config/Base.xcconfig
#
# ALLOW_DIRTY=1 writes a test build to an isolated directory under build/release-test/.
#
# Output: build/release/DanDanPane-<version>.dmg and DanDanPane-<version>.dmg.sha256
#
# Every release must be signed with the same certificate: macOS ties the Accessibility
# permission to it, so a user who updates keeps the permission.

set -euo pipefail

ROOT=${0:A:h:h}
cd "$ROOT"

# Public certificate fingerprints. SHA-1 selects the keychain identity, and SHA-256
# verifies the certificate embedded in each architecture of the packaged app.
SIGNING_SHA1=2242F0A2334542A89000B7C356ABB3981F47AB70
SIGNING_SHA256=f940cab06cdf6bfe471ce624aaa7b5541f723c62fa22751c54f84e4a8aaccf76
VERSION=$(sed -n 's/^MARKETING_VERSION *= *//p' Config/Base.xcconfig)
TAG="v$VERSION"

fail() { print -u2 "error: $*"; exit 1; }
step() { print "\n==> $*"; }

# --- Checks -------------------------------------------------------------------------------

[[ $VERSION =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || fail "MARKETING_VERSION must be in major.minor.patch format"
BUILD_COMMIT=$(git rev-parse HEAD)
TEST_BUILD=${ALLOW_DIRTY:-0}

if [[ $TEST_BUILD != 1 ]]; then
    [[ $(git branch --show-current) == main ]] || fail "run releases from main, or set ALLOW_DIRTY=1 for a test build"
    [[ -z $(git status --porcelain) ]] || fail "the working tree has uncommitted changes; commit or stash them first"
    if git rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
        fail "tag $TAG already exists; raise MARKETING_VERSION in Config/Base.xcconfig"
    fi
fi

# A self-signed certificate is not trusted by the system, so look without -v (valid only).
if ! security find-identity -p codesigning | grep -F " $SIGNING_SHA1 " >/dev/null; then
    fail "the DanDanPane Self-Signed identity was not found in the keychain (see docs/DEVELOPMENT.md)"
fi

if [[ $TEST_BUILD == 1 ]]; then
    mkdir -p "$ROOT/build/release-test"
    OUT=$(mktemp -d "$ROOT/build/release-test/DanDanPane-$VERSION.XXXXXX")
else
    OUT="$ROOT/build/release"
    mkdir -p "$OUT"
fi
WORK=$(mktemp -d "$OUT/.build.XXXXXX")
ARCHIVE="$WORK/DanDanPane-$VERSION.xcarchive"
DMG="$WORK/DanDanPane-$VERSION.dmg"
MOUNT=""
cleanup() {
    if [[ -n $MOUNT ]]; then
        hdiutil detach "$MOUNT" >/dev/null || return
    fi
    rm -rf "$WORK"
}
trap cleanup EXIT

# --- Build --------------------------------------------------------------------------------

step "Archiving DanDanPane $VERSION (Release)"
# Xcode signs ad-hoc here; the app is re-signed below with codesign. That keeps the release
# independent of the local Signing.local.xcconfig and of Xcode's team requirements.
xcodebuild archive \
    -project DanDanPane.xcodeproj \
    -scheme DanDanPane \
    -configuration Release \
    -destination 'generic/platform=macOS' \
    -archivePath "$ARCHIVE" \
    CODE_SIGN_STYLE=Manual \
    CODE_SIGN_IDENTITY=- \
    DEVELOPMENT_TEAM= \
    -quiet

APP="$ARCHIVE/Products/Applications/DanDanPane.app"
[[ -d $APP ]] || fail "the archive has no DanDanPane.app"

# The app has no nested code (frameworks, helpers, extensions). If that changes, sign those
# first, inside out, before the app itself.
NESTED=$(find "$APP/Contents" \( -name '*.framework' -o -name '*.dylib' -o -name '*.app' -o -name '*.appex' -o -name '*.xpc' \) -print)
[[ -z $NESTED ]] || fail "the app now contains nested code; teach this script to sign it:\n$NESTED"

step "Signing with DanDanPane Self-Signed (hardened runtime)"
codesign --force --options runtime --timestamp=none \
    --preserve-metadata=identifier \
    --sign "$SIGNING_SHA1" "$APP"

# --- DMG ----------------------------------------------------------------------------------

step "Creating $DMG:t"
STAGE="$WORK/stage"
mkdir "$STAGE" "$WORK/mount"
ditto "$APP" "$STAGE/DanDanPane.app"
xattr -cr "$STAGE/DanDanPane.app"
ln -s /Applications "$STAGE/Applications"
diskutil image create from \
    --format UDZO \
    --volumeName "DanDanPane $VERSION" \
    "$STAGE" "$DMG" >/dev/null
hdiutil verify "$DMG" >/dev/null

# --- Verify the packaged app ---------------------------------------------------------------

step "Verifying the app inside the DMG"
diskutil image attach --readOnly --mountOptions nobrowse --mountPoint "$WORK/mount" "$DMG" >/dev/null
MOUNT="$WORK/mount"
APP="$MOUNT/DanDanPane.app"
codesign --verify --deep --strict --verbose=2 "$APP"

ARCHITECTURES=$(lipo -archs "$APP/Contents/MacOS/DanDanPane")
for arch in ${(z)ARCHITECTURES}; do
    CERT_PREFIX="$WORK/certificate-$arch-"
    ENTITLEMENTS="$WORK/entitlements-$arch.plist"
    SIGNATURE=$(codesign -dvv --arch "$arch" --extract-certificates="$CERT_PREFIX" \
        --entitlements "$ENTITLEMENTS" --xml "$APP" 2>&1) || fail "$arch: $SIGNATURE"
    [[ -s "$CERT_PREFIX"0 ]] || fail "$arch: signature has no embedded signing certificate"
    FINGERPRINT=$(shasum -a 256 "$CERT_PREFIX"0 | cut -d ' ' -f 1)
    [[ $FINGERPRINT == "$SIGNING_SHA256" ]] || fail "$arch: unexpected signing certificate"
    print -r -- "$SIGNATURE" | grep -Fx 'TeamIdentifier=not set' >/dev/null \
        || fail "$arch: unexpected TeamIdentifier in the signature"
    print -r -- "$SIGNATURE" | grep -E 'flags=0x[[:xdigit:]]+\([^)]*runtime[^)]*\)' >/dev/null \
        || fail "$arch: the hardened runtime is off"
    if [[ -s $ENTITLEMENTS && $(plutil -convert json -o - "$ENTITLEMENTS") != '{}' ]]; then
        fail "$arch: the app carries unexpected entitlements"
    fi
done

BUNDLE_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")
[[ $BUNDLE_ID == com.imkohenauser.dandanpane ]] || fail "unexpected bundle ID $BUNDLE_ID"
BUILT_VERSION=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")
[[ $BUILT_VERSION == "$VERSION" ]] || fail "the app says version $BUILT_VERSION, expected $VERSION"

print "Designated requirement:"
codesign -d -r- "$APP" 2>&1 | sed -n 's/^designated => /  /p'

hdiutil detach "$MOUNT" >/dev/null
MOUNT=""
(cd "$WORK" && shasum -a 256 "$DMG:t" > "$DMG:t.sha256")

if [[ $TEST_BUILD != 1 ]]; then
    [[ $(git rev-parse HEAD) == "$BUILD_COMMIT" && -z $(git status --porcelain) ]] \
        || fail "the checked-out source changed during the build"
fi
rm -rf "$OUT/$ARCHIVE:t"
mv "$ARCHIVE" "$OUT/"
mv -f "$DMG" "$DMG.sha256" "$OUT/"
DMG="$OUT/$DMG:t"

step "Done"
print "  $DMG"
print "  $(cat "$DMG.sha256")"
if [[ $TEST_BUILD == 1 ]]; then
    print "Test build for local verification. Create a release from clean main."
else
    print "\nNext: test it as a downloaded file (see docs/DEVELOPMENT.md), then"
    print "  git tag $TAG $BUILD_COMMIT && git push origin $TAG"
    print "  gh release create $TAG \"$DMG\" \"$DMG.sha256\" --verify-tag --prerelease --draft"
fi
