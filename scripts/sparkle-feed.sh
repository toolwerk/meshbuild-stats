#!/usr/bin/env bash
# Signiert das DMG mit dem Update-Schlüssel (Ed25519) und schreibt appcast.xml daneben, den
# Feed für das Release `updates` (docs/release.md). scripts/release.sh ruft es am Ende auf;
# der Workflow release.yml in einem eigenen Schritt, damit der Schlüssel nie den Build
# erreicht. Nach dem Muster von amiscara-edit.
#
#   scripts/sparkle-feed.sh <dmg> <version> <build>
#
# Der Schlüssel kommt aus SPARKLE_ED_PRIVATE_KEY (CI, Ausgabe von `generate_keys -x`) oder
# sonst aus dem Schlüsselbund (Konto meshbuild-stats), nie aus dem Repo.
set -euo pipefail

fail() { echo "sparkle-feed: $*" >&2; exit 1; }

dmg="${1:-}" version="${2:-}" build="${3:-}"
[[ -n "$dmg" && -n "$version" && -n "$build" ]] || fail "Aufruf: sparkle-feed.sh <dmg> <version> <build>"
[[ -f "$dmg" ]] || fail "kein DMG unter $dmg"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Version ist kein X.Y.Z: $version"
[[ "$build" =~ ^[1-9][0-9]*$ ]] || fail "Build-Nummer ist keine Zahl über 0: $build"
# Pfad vor dem Wechsel ins Repo auflösen, damit ein relativer Pfad geht.
dmg="$(cd "$(dirname "$dmg")" && pwd)/$(basename "$dmg")"
cd "$(dirname "$0")/.."

repo_url="https://github.com/toolwerk/meshbuild-stats"
# Sparkle kommt als Swift-Paket; seine Werkzeuge liegen in den Paket-Artefakten des
# Release-Builds oder eines lokalen Builds.
sign_update=$(find build/release/SourcePackages/artifacts build/SourcePackages/artifacts \
    -path '*/old_dsa_scripts' -prune -o -type f -name sign_update -print 2>/dev/null | head -1 || true)
[[ -n "$sign_update" && -x "$sign_update" ]] || fail "sign_update von Sparkle fehlt, erst bauen (make build)"

if [[ -n "${SPARKLE_ED_PRIVATE_KEY:-}" ]]; then
    key_file=$(mktemp "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/sparkle.XXXXXX")
    trap 'rm -f "$key_file"' EXIT
    chmod 600 "$key_file"
    printf '%s' "$SPARKLE_ED_PRIVATE_KEY" >"$key_file"
    unset SPARKLE_ED_PRIVATE_KEY
    # Ausgabe bei einem Fehler nicht zeigen: sign_update nennt dann auf stdout den Schlüssel
    # selbst, und das Log des Workflows ist öffentlich.
    signature=$("$sign_update" -f "$key_file" "$dmg" 2>/dev/null) || fail "sign_update gescheitert (Schlüssel in SPARKLE_ED_PRIVATE_KEY prüfen)"
else
    signature=$("$sign_update" --account meshbuild-stats "$dmg" 2>&1) || fail "sign_update gescheitert: $signature"
fi
ed_signature=$(sed -nE 's/.*sparkle:edSignature="([^"]+)".*/\1/p' <<<"$signature")
length=$(sed -nE 's/.*length="([0-9]+)".*/\1/p' <<<"$signature")
[[ -n "$ed_signature" && -n "$length" ]] || fail "Ausgabe von sign_update nicht lesbar: $signature"
# Passt der Schlüssel zu SUPublicEDKey der App? Sonst lehnten alle installierten Apps das
# Update stumm ab.
public_key="$(plutil -extract SUPublicEDKey raw -o - Config/Info.plist)"
swift scripts/ed25519-verify.swift "$public_key" "$ed_signature" "$dmg" \
    || fail "Signatur passt nicht zu SUPublicEDKey in Config/Info.plist (falscher Schlüssel?)"

tag="v$version"
appcast="$(dirname "$dmg")/appcast.xml"
pub_date="$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')"
cat >"$appcast" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Mesh Build Stats</title>
    <link>$repo_url/releases/download/updates/appcast.xml</link>
    <description>Signierte Versionen von Mesh Build Stats</description>
    <language>de</language>
    <item>
      <title>Version $version</title>
      <pubDate>$pub_date</pubDate>
      <sparkle:version>$build</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <sparkle:releaseNotesLink>$repo_url/releases/tag/$tag</sparkle:releaseNotesLink>
      <enclosure url="$repo_url/releases/download/$tag/$(basename "$dmg")" length="$length" type="application/octet-stream" sparkle:edSignature="$ed_signature"/>
    </item>
  </channel>
</rss>
EOF
xmllint --noout "$appcast" || fail "$appcast ist kein gültiges XML"
echo "Feed: $appcast (Release $tag, Build $build)"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    echo "appcast=$appcast" >>"$GITHUB_OUTPUT"
fi
