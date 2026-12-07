# Release

Weitergegeben wird die App außerhalb des App Stores: mit Developer ID signiert, von Apple
notarisiert, das Ticket an App und DMG angeheftet (die App zuerst, damit sie auch nach dem
Kopieren nach Programme ohne Netz startet). Gebaut wird auf GitHub im Workflow
[`release.yml`](../.github/workflows/release.yml) auf dem Mac-Runner der Organisation
(`ci-mac-01`), ausgelöst durch einen Tag `v<X.Y.Z>`.

Jeder Pull Request und jeder Push auf `main` läuft durch [`ci.yml`](../.github/workflows/ci.yml):
Tests des Kerns, Build von App und Widgets ohne Signatur.

## Version

- `MARKETING_VERSION` in `project.yml` ist die Version (Semantic Versioning, Beginn `0.1.0`).
  `CURRENT_PROJECT_VERSION` folgt ihr.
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

```sh
scripts/ci-secrets.sh --key-id <id> --issuer-id <uuid> --key AuthKey_<id>.p8 --devid developer-id.p12
```

Danach die `.p12` löschen.

## Release bauen

1. Auf einem Branch `MARKETING_VERSION` in `project.yml` anheben und den Abschnitt in
   `CHANGELOG.md` schreiben; PR, Merge.
2. Auf dem aktuellen `main` taggen und pushen:

   ```sh
   git switch main && git pull
   git tag -a v0.1.0 -m "Mesh Build Stats 0.1.0"
   git push origin v0.1.0
   ```

3. Der Workflow baut, notarisiert und legt das Release `v0.1.0` mit
   `Mesh-Build-Stats-0.1.0.dmg` an. Ohne Tag (Actions › Release › Run workflow) baut er nur
   und legt das DMG als Artefakt ab.

## Lokal

`make release` baut dasselbe DMG auf diesem Mac, mit dem Developer-ID-Zertifikat aus dem
Schlüsselbund. Notarisiert wird mit einem Profil aus `xcrun notarytool store-credentials`
(`NOTARY_PROFILE=<name> make release`); `SKIP_NOTARIZE=1 make release` signiert nur.

## Noch offen

- Updates in der App (Sparkle) fehlen; bis dahin von Hand neu installieren.
- Das Repo ist öffentlich: Releases laden ohne Anmeldung, auch für den Update-Check (#22).
  Workflows aus Pull Requests fremder Forks laufen erst nach Freigabe (Actions-Einstellung
  „Require approval for all external contributors“).
