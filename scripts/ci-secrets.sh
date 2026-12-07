#!/usr/bin/env bash
# Legt die Signierdaten für .github/workflows/release.yml als Repository-Secrets an.
# Einmal auf einem Mac mit angemeldetem `gh` ausführen; nichts landet im Repo oder auf der Platte.
#
#   scripts/ci-secrets.sh [--key-id <id> --issuer-id <uuid> --key <AuthKey_<id>.p8> --devid <developer-id.p12>] [--sparkle <datei>]
#
# Die vier Apple-Angaben gehören zusammen (alle oder keine); --sparkle geht auch allein und
# legt den Update-Schlüssel (Ausgabe von `generate_keys -x <datei>`) als
# SPARKLE_ED_PRIVATE_KEY ab. Das Passwort der .p12-Datei wird abgefragt und nicht
# angezeigt. Siehe docs/release.md.
# Nach dem Muster von amiscara-edit (scripts/apple-ci-secrets.sh).
set -euo pipefail

key_id="" issuer_id="" key="" devid="" sparkle=""

die() { echo "ci-secrets: $*" >&2; exit 1; }
usage() { sed -n '5p' "$0" | sed 's/^# //' >&2; exit 1; }

while [[ $# -gt 0 ]]; do
    case "$1" in
        --key-id) key_id="${2:-}"; shift 2 ;;
        --issuer-id) issuer_id="${2:-}"; shift 2 ;;
        --key) key="${2:-}"; shift 2 ;;
        --devid) devid="${2:-}"; shift 2 ;;
        --sparkle) sparkle="${2:-}"; shift 2 ;;
        *) usage ;;
    esac
done

apple=0
if [[ -n "$key_id" || -n "$issuer_id" || -n "$key" || -n "$devid" ]]; then
    [[ -n "$key_id" && -n "$issuer_id" && -n "$key" && -n "$devid" ]] || usage
    [[ -f "$key" ]] || die "keine Datei unter $key"
    [[ -f "$devid" ]] || die "keine Datei unter $devid"
    apple=1
fi
if [[ -n "$sparkle" ]]; then
    [[ -f "$sparkle" ]] || die "keine Datei unter $sparkle"
    [[ -s "$sparkle" ]] || die "$sparkle ist leer"
fi
[[ $apple -eq 1 || -n "$sparkle" ]] || usage
command -v gh >/dev/null || die "gh fehlt (brew install gh)"
repo=$(cd "$(dirname "$0")" && gh repo view --json nameWithOwner --jq .nameWithOwner)

secret() { gh secret set "$1" --repo "$repo"; }

# Liest das Passwort ohne Anzeige und prüft, dass es die .p12 öffnet.
p12_password() {
    local file="$1" password
    read -r -s -p "Passwort von $(basename "$file"): " password </dev/tty
    echo >&2
    openssl pkcs12 -in "$file" -nokeys -passin fd:3 -legacy >/dev/null 2>&1 3<<<"$password" \
        || openssl pkcs12 -in "$file" -nokeys -passin fd:3 >/dev/null 2>&1 3<<<"$password" \
        || die "falsches Passwort für $file"
    printf '%s' "$password"
}

echo "Repository-Secrets von $repo"
if [[ $apple -eq 1 ]]; then
    password=$(p12_password "$devid")
    printf '%s' "$key_id" | secret APPLE_API_KEY_ID
    printf '%s' "$issuer_id" | secret APPLE_API_ISSUER_ID
    base64 <"$key" | secret APPLE_API_KEY_P8
    base64 <"$devid" | secret APPLE_DEVID_P12
    printf '%s' "$password" | secret APPLE_DEVID_P12_PASSWORD
    unset password
    # Schützt nur den temporären Schlüsselbund auf dem Runner.
    openssl rand -base64 24 | tr -d '\n' | secret KEYCHAIN_PASSWORD
fi
if [[ -n "$sparkle" ]]; then
    # Wie ihn sign_update -f liest: der base64-Text aus generate_keys -x, ohne Zeilenende.
    tr -d '\n' <"$sparkle" | secret SPARKLE_ED_PRIVATE_KEY
fi

echo "Fertig. Prüfen unter Settings › Secrets and variables › Actions."
