#!/usr/bin/env bash
# Baut die App für die Weitergabe: Release, mit Developer ID signiert, von Apple notarisiert,
# Ticket an App und DMG angeheftet. Läuft im Workflow release.yml und lokal (`make release`).
#
# Notarisierung, eins von beiden:
#   APPLE_API_KEY_PATH, APPLE_API_KEY_ID, APPLE_API_ISSUER_ID   App Store Connect API (CI)
#   NOTARY_PROFILE=<name>                                        Profil aus `notarytool store-credentials`
# SKIP_NOTARIZE=1 baut und signiert nur (zum Prüfen der Signatur).
#
# Am Ende schreibt scripts/sparkle-feed.sh den signierten Update-Feed appcast.xml neben das
# DMG (Schlüssel aus dem Schlüsselbund); RELEASE_FEED=0 lässt das aus. Im Workflow signiert
# ein eigener Schritt, damit der Schlüssel nie den Build erreicht.
#
# Build-Nummer: Zahl der Commits bis HEAD, die Sparkle vergleicht (docs/release.md).
#
# Gibt im Workflow `dmg`, `version` und `build` als Step-Ausgaben weiter.
set -euo pipefail
cd "$(dirname "$0")/.."

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
TEAM_ID=7N2W4T6UPV
IDENTITY="Developer ID Application"
BUILD_DIR=build/release
APP="$BUILD_DIR/Build/Products/Release/Mesh Build Stats.app"

fail() { echo "release: $*" >&2; exit 1; }

version="$(sed -n 's/^ *MARKETING_VERSION: "\(.*\)"$/\1/p' project.yml | head -1)"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "MARKETING_VERSION in project.yml fehlt oder ist kein X.Y.Z: '$version'"
# Im Workflow muss der Tag zur Version passen, sonst trägt das DMG eine falsche Nummer.
if [[ -n "${RELEASE_TAG:-}" && "$RELEASE_TAG" != "v$version" ]]; then
    fail "Tag $RELEASE_TAG passt nicht zu MARKETING_VERSION $version"
fi
# Ein Tag wird zum Update aller installierten Apps; nur geprüfter Code von main.
if [[ -n "${RELEASE_TAG:-}" ]]; then
    git merge-base --is-ancestor HEAD origin/main || fail "Tag $RELEASE_TAG liegt nicht auf main"
fi
dmg="build/Mesh-Build-Stats-$version.dmg"

# Ein flacher Klon zählt zu wenige Commits; die Build-Nummer fiele unter die des letzten
# Releases, und installierte Apps sähen das Update nie.
[[ "$(git rev-parse --is-shallow-repository)" == "false" ]] || fail "flacher Klon, Build-Nummer wäre falsch (fetch-depth: 0)"
build="$(git rev-list --count HEAD)"
public_key="$(plutil -extract SUPublicEDKey raw -o - Config/Info.plist 2>/dev/null || true)"
[[ -n "$public_key" && "$public_key" != __* ]] || fail "SUPublicEDKey in Config/Info.plist fehlt"

echo "Mesh Build Stats $version ($build)"
rm -rf "$BUILD_DIR"
xcodegen generate --quiet
xcodebuild -project MeshBuildStats.xcodeproj -scheme MeshBuildStats -configuration Release \
    -destination "generic/platform=macOS" -derivedDataPath "$BUILD_DIR" -quiet build \
    CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="$IDENTITY" DEVELOPMENT_TEAM="$TEAM_ID" \
    OTHER_CODE_SIGN_FLAGS=--timestamp CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
    CURRENT_PROJECT_VERSION="$build"

# Xcode signiert beim Einbetten nur Sparkle.framework selbst; Autoupdate, Updater.app und
# die XPC-Dienste behalten Sparkles Ad-hoc-Signatur, und die Notarisierung lehnt ab. Von
# innen nach außen nachsignieren (Sparkle-Doku „Code Signing“), zuletzt die App ohne --deep,
# damit die Widget-Erweiterung ihre Signatur behält.
sign() { codesign --force --sign "$IDENTITY" --options runtime --timestamp "$@"; }
sparkle="$APP/Contents/Frameworks/Sparkle.framework"
sign "$sparkle/Versions/B/XPCServices/Installer.xpc"
sign --preserve-metadata=entitlements "$sparkle/Versions/B/XPCServices/Downloader.xpc"
sign "$sparkle/Versions/B/Autoupdate"
sign "$sparkle/Versions/B/Updater.app"
sign "$sparkle"
sign --preserve-metadata=entitlements "$APP"
for helper in "$sparkle/Versions/B/Updater.app" "$sparkle/Versions/B/Autoupdate"; do
    codesign -dvv "$helper" 2>&1 | grep "^Authority=Developer ID Application" >/dev/null \
        || fail "$(basename "$helper") ist nicht mit Developer ID signiert"
done
[[ "$(plutil -extract CFBundleVersion raw -o - "$APP/Contents/Info.plist")" == "$build" ]] \
    || fail "CFBundleVersion der App ist nicht $build"

codesign --verify --strict --deep "$APP"
codesign -dvv "$APP" 2>&1 | grep -E "^Authority=Developer ID Application|^TeamIdentifier=$TEAM_ID" >/dev/null \
    || fail "App ist nicht mit Developer ID ($TEAM_ID) signiert"
# Debug-Berechtigung (get-task-allow) verhindert die Notarisierung.
if codesign -d --entitlements - "$APP" 2>/dev/null | grep -q "get-task-allow"; then
    fail "App trägt com.apple.security.get-task-allow"
fi

# Zugangsdaten für notarytool; leer bei SKIP_NOTARIZE=1.
auth=()
if [[ "${SKIP_NOTARIZE:-}" != "1" ]]; then
    if [[ -n "${APPLE_API_KEY_PATH:-}" ]]; then
        [[ -n "${APPLE_API_KEY_ID:-}" && -n "${APPLE_API_ISSUER_ID:-}" ]] || fail "APPLE_API_KEY_ID oder APPLE_API_ISSUER_ID fehlt"
        auth=(--key "$APPLE_API_KEY_PATH" --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER_ID")
    elif [[ -n "${NOTARY_PROFILE:-}" ]]; then
        auth=(--keychain-profile "$NOTARY_PROFILE")
    else
        fail "Keine Zugangsdaten für notarytool (APPLE_API_KEY_* oder NOTARY_PROFILE), oder SKIP_NOTARIZE=1"
    fi
fi

# Reicht eine Datei bei Apple ein und wartet auf das Ergebnis. Bei „Invalid“ steht das
# Protokoll im Log, und das Skript bricht ab.
notarize() {
    local file="$1" out id
    out="$(xcrun notarytool submit "$file" "${auth[@]}" --wait --timeout 30m --output-format plist)" \
        || fail "notarytool submit für $file gescheitert"
    id="$(plutil -extract id raw -o - - <<<"$out" 2>/dev/null || true)"
    if [[ "$(plutil -extract status raw -o - - <<<"$out" 2>/dev/null)" != "Accepted" ]]; then
        [[ -n "$id" ]] && xcrun notarytool log "$id" "${auth[@]}" || true
        fail "Apple hat $file nicht angenommen"
    fi
    echo "Notarisiert: $file ($id)"
}

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT

# Erst die App selbst notarisieren und das Ticket anheften: Sie wird aus dem DMG
# herauskopiert und muss auch beim ersten Start ohne Netz durch Gatekeeper.
if [[ ${#auth[@]} -gt 0 ]]; then
    ditto -c -k --keepParent "$APP" "$stage/app.zip"
    notarize "$stage/app.zip"
    rm -f "$stage/app.zip"
    xcrun stapler staple "$APP"
    xcrun stapler validate "$APP"
    spctl --assess --type execute -vv "$APP"
fi

# DMG mit Verknüpfung auf /Programme zum Hineinziehen.
mkdir "$stage/dmg"
ditto "$APP" "$stage/dmg/Mesh Build Stats.app"
ln -s /Applications "$stage/dmg/Applications"
rm -f "$dmg"
hdiutil create -quiet -volname "Mesh Build Stats" -srcfolder "$stage/dmg" -fs HFS+ -format UDZO -ov "$dmg"
codesign --sign "$IDENTITY" --timestamp "$dmg"

if [[ ${#auth[@]} -eq 0 ]]; then
    echo "Nicht notarisiert (SKIP_NOTARIZE=1): $dmg"
else
    notarize "$dmg"
    xcrun stapler staple "$dmg"
    xcrun stapler validate "$dmg"
    spctl --assess --type open --context context:primary-signature -vv "$dmg"
fi

shasum -a 256 "$dmg"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    { echo "dmg=$dmg"; echo "version=$version"; echo "build=$build"; } >>"$GITHUB_OUTPUT"
fi

# Erst nach dem Anheften signieren: stapler ändert das DMG.
if [[ "${RELEASE_FEED:-1}" != "0" ]]; then
    scripts/sparkle-feed.sh "$dmg" "$version" "$build"
fi
