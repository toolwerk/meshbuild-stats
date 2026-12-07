# Release

Weitergegeben wird die App außerhalb des App Stores: mit Developer ID signiert, von Apple
notarisiert, das Ticket an App und DMG angeheftet (die App zuerst, damit sie auch nach dem
Kopieren nach Programme ohne Netz startet). Installierte Apps aktualisieren sich danach
selbst über Sparkle (Abschnitt „Updates“). Gebaut wird auf GitHub im Workflow
[`release.yml`](../.github/workflows/release.yml) auf dem Mac-Runner der Organisation
(`ci-mac-01`), ausgelöst durch einen Tag `v<X.Y.Z>`.

Jeder Pull Request und jeder Push auf `main` läuft durch [`ci.yml`](../.github/workflows/ci.yml):
Tests des Kerns, Build von App und Widgets ohne Signatur.

## Version

- `MARKETING_VERSION` in `project.yml` ist die Version (Semantic Versioning, Beginn `0.1.0`).
- Die Build-Nummer (`CFBundleVersion`), die Sparkle vergleicht, setzt `scripts/release.sh`
  auf die Zahl der Commits bis zum Tag (`git rev-list --count HEAD`); sie steigt mit jedem
  Merge, ohne dass jemand sie hochzählt. Ein flacher Klon bricht ab, weil er zu wenige
  Commits zählt. In `project.yml` steht `0`: Eigene Builds (`make install`, `make run`)
  suchen keine Updates und ersetzen sich nicht durch das letzte Release.
- Jede Version hat in [`CHANGELOG.md`](../CHANGELOG.md) einen Abschnitt `## X.Y.Z`. Fehlt er,
  bricht der Workflow vor dem Release ab.
- Der Tag `vX.Y.Z` muss zur Version passen, sonst bricht `scripts/release.sh` ab.

## Einmalige Einrichtung

Die Signierdaten liegen als Repository-Secrets; `scripts/ci-secrets.sh` legt sie an, ohne
dass etwas im Repo oder auf der Platte landet. Gebraucht werden:

1. **Developer-ID-Zertifikat** des Teams `7N2W4T6UPV` als `.p12`: in der Schlüsselbundverwaltung
   „Developer ID Application: …“ samt privatem Schlüssel exportieren, mit Passwort.
2. **App Store Connect API-Schlüssel** für `notarytool` (appstoreconnect.apple.com › Benutzer
   und Zugriff › Integrationen › Team-Schlüssel, Rolle „Developer“): Key-ID, Issuer-ID und die
   Datei `AuthKey_<id>.p8`. Derselbe Schlüssel wie bei amiscara-edit geht auch.
3. **Update-Schlüssel** (Ed25519) für Sparkle, Abschnitt „Updates“.

```sh
scripts/ci-secrets.sh --key-id <id> --issuer-id <uuid> --key AuthKey_<id>.p8 --devid developer-id.p12
scripts/ci-secrets.sh --sparkle "$key"     # Datei aus Abschnitt „Updates“, außerhalb des Repos
```

Danach `.p12` und Schlüsseldatei löschen.

## Release bauen

1. Auf einem Branch `MARKETING_VERSION` in `project.yml` anheben und den Abschnitt in
   `CHANGELOG.md` schreiben; PR, Merge.
2. Auf dem aktuellen `main` taggen und pushen:

   ```sh
   git switch main && git pull
   git tag -a v0.1.0 -m "Mesh Build Stats 0.1.0"
   git push origin v0.1.0
   ```

3. Der Workflow baut, notarisiert, signiert das DMG für Updates und legt das Release
   `v0.1.0` mit `Mesh-Build-Stats-0.1.0.dmg` an. Danach ersetzt er `appcast.xml` im Release
   `updates`; ab dann finden installierte Apps die Version. Ohne Tag (Actions › Release ›
   Run workflow) baut er nur und legt DMG und `appcast.xml` als Artefakt ab.

## Lokal

`make release` baut dasselbe DMG auf diesem Mac, mit dem Developer-ID-Zertifikat aus dem
Schlüsselbund. Notarisiert wird mit einem Profil aus `xcrun notarytool store-credentials`
(`NOTARY_PROFILE=<name> make release`); `SKIP_NOTARIZE=1 make release` signiert nur. Am Ende
schreibt es `build/appcast.xml`, signiert mit dem Schlüssel aus dem Schlüsselbund
(`RELEASE_FEED=0` lässt das aus). Hochgeladen wird lokal nichts.

## Updates

Die App nutzt [Sparkle](https://sparkle-project.org) (SPEC §7). Sie liest
`https://github.com/toolwerk/meshbuild-stats/releases/download/updates/appcast.xml`, prüft
die Ed25519-Signatur des DMG gegen `SUPublicEDKey` in `Config/Info.plist` und setzt die
neue Version beim Beenden ein. Das Repo ist öffentlich, Feed und DMG laden ohne Anmeldung.

- **Feed:** `scripts/sparkle-feed.sh <dmg> <version> <build>` signiert das fertige DMG
  (nach dem Anheften des Tickets, das die Datei ändert) und schreibt `appcast.xml` mit
  einem Eintrag. Vorher prüft es die Signatur gegen `SUPublicEDKey`
  (`scripts/ed25519-verify.swift`), damit ein falscher Schlüssel im Secret auffällt. Der
  Workflow lädt ihn nach dem Release der Version ins Release `updates`
  (Vorabversion, wird nie „Latest“); vorher zeigte der Feed auf ein DMG, das es noch nicht
  gibt.
- **Nur von `main`:** Jedes Release wird zum Update aller installierten Apps. Liegt der Tag
  nicht auf `main`, bricht `scripts/release.sh` ab. Das schützt vor einem versehentlichen
  Tag, nicht vor Absicht: Wer Tags pushen darf, kann die Prüfung im getaggten Commit
  entfernen. Dagegen hilft nur eine Regel auf GitHub (Tag-Ruleset für `v*`, Environment).
- **Signatur der Helfer:** Xcode signiert beim Einbetten nur `Sparkle.framework`, nicht
  `Autoupdate`, `Updater.app` und die XPC-Dienste; ohne Nachsignieren lehnt Apple die
  Notarisierung ab. `scripts/release.sh` signiert sie von innen nach außen nach und bricht
  ab, wenn `Updater.app` oder `Autoupdate` keine Developer ID tragen.
- **Erste Version mit Updates** ist 0.2.0. Wer 0.1.x hat, installiert 0.2.0 einmal von Hand.

### Schlüssel

Der private Schlüssel liegt im Schlüsselbund dieses Macs (Konto `meshbuild-stats`) und als
Secret `SPARKLE_ED_PRIVATE_KEY`, nie im Repo. Ohne ihn lässt sich keine installierte Version
mehr aktualisieren; deshalb zusätzlich im Passwortmanager sichern.

```sh
make build                                   # lädt Sparkle samt Werkzeugen
bin=build/SourcePackages/artifacts/sparkle/Sparkle/bin
$bin/generate_keys --account meshbuild-stats -p   # öffentlicher Schlüssel (SUPublicEDKey)
key="$(mktemp -d)/sparkle-key.txt"          # außerhalb des Repos, nie committen
$bin/generate_keys --account meshbuild-stats -x "$key"   # privaten exportieren
scripts/ci-secrets.sh --sparkle "$key"
# Inhalt der Datei im Passwortmanager ablegen, dann löschen
rm "$key"
```

Auf einem anderen Mac holt `generate_keys --account meshbuild-stats -f "$key"` den
Schlüssel aus dem Passwortmanager in den Schlüsselbund, mit `$key` wie oben außerhalb des
Repos (`mktemp -d`) und danach gelöscht. Einen neuen Schlüssel nur im
Notfall erzeugen: Installierte Apps kennen nur den alten und müssten von Hand neu
installiert werden.

## Hinweis

Das Repo ist öffentlich: Releases laden ohne Anmeldung, auch für den Update-Check.
Workflows aus Pull Requests fremder Forks laufen erst nach Freigabe (Actions-Einstellung
„Require approval for all external contributors“).
