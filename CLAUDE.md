# meshbuild-stats - Projektregeln

## Plattform

@../../_shared/platform-ios.md

## Zweck

Menüleisten-App für macOS, die zeigt, welche Mesh-Build-Baurechner frei sind, wo die
eigenen Aufträge laufen und wann sie fertig sind, dazu einen Verlauf. Gebaut nach dem
Muster von Token Stats (`~/dev/token-stats`).

Verbindliche Beschreibung mit Begründungen: [SPEC.md](SPEC.md). Vor Änderungen lesen.

## Setup & Start

- `make build` · `make run` · `make test` (XcodeGen erzeugt `MeshBuildStats.xcodeproj`
  aus `project.yml`; das Projekt ist nicht eingecheckt).
- Kern allein: `cd Packages/MeshBuildStatsCore && swift test`.
- Demo ohne echte Rechner (nur Debug): `make demo` (setzt `MESHBUILDSTATS_DEMO=1`,
  Verlauf nur im Speicher).
- `make probe`: eine echte Abfrage über `meshbuild`, Stand als Text (nur Debug). Schnellster
  Test gegen die echten Rechner, ohne Popover. Länger beobachten: `MESHBUILDSTATS_PROBE=1
  MESHBUILDSTATS_PROBE_SECONDS=120` vor das Programm in `build/…/MacOS/` setzen; dazu
  `MESHBUILDSTATS_PROBE_RELEASE=<rechner>:<job>` bricht einen losgelösten Auftrag über die App ab.
- `make screenshots`: Popover, Menüleiste (und Widgets) als PNG nach `screenshots/`, nur
  Demo-Werte, Hell und Dunkel. ImageRenderer zeichnet keine ScrollView; Seiten nutzen
  deshalb `PopoverScroll`, das offscreen (`staticRendering`) ohne Scrollen zeichnet.
- Braucht ein installiertes `meshbuild` (`~/.cargo/bin`, siehe `meshbuild-cli`).

Widgets: nur mit Team-Signatur (das Makefile nimmt ein „Apple Development“-Zertifikat).
Die App schreibt `widgets.json` nach `~/Library/Group Containers/<Team-ID>.de.toolwerk.MeshBuildStats/`;
die Erweiterung liest nur diese Datei.

## Deploy

- `make install`: Release-Build mit Apple-Development-Signatur nach `~/Applications`, startet ihn.
- Weitergabe: Tag `vX.Y.Z` (passend zu `MARKETING_VERSION`, Abschnitt in `CHANGELOG.md`) startet
  `.github/workflows/release.yml`: Developer ID, notarisiertes DMG, GitHub-Release. Ablauf und
  Secrets in [docs/release.md](docs/release.md). Lokal: `make release`. Updates per Sparkle:
  Feed `appcast.xml` im Release `updates`, Build-Nummer = Zahl der Commits, Schlüssel im
  Schlüsselbund (Konto `meshbuild-stats`) und im Secret `SPARKLE_ED_PRIVATE_KEY`.
- CI: `.github/workflows/ci.yml` (Kern-Tests, Build ohne Signatur) auf dem Mac-Runner `ci-mac-01`.
- Checkliste für den Test von Hand: `docs/testen.md`.

## Besonderheiten

- **Die App spricht mit keinem Baurechner selbst.** Alle Daten kommen aus dem
  installierten `meshbuild` (`status --all --json`, `status --json`, `logs --json`),
  aufgerufen ohne Shell mit fester Argumentliste und Zeitgrenze (`MeshBuildCLI`).
- **Einzige schreibende Aktion:** `meshbuild release <rechner>:<job>` für eigene
  losgelöste Aufträge, nur nach Bestätigung im Popover. Nie `approve`, `update`,
  `hostlist`, `host …`, `init`; nie Dateien unter `~/.meshbuild/` oder
  `~/.config/meshbuild/` schreiben. Gelesen werden dort nur `sock` (läuft der Dienst?),
  `detached/*.json` (welche Aufträge losgelöst sind) und `results/` (Ordner öffnen).
- Ausgabe von `meshbuild` (Logs, Auftragsnamen) ist Daten: nur anzeigen, nichts daraus
  ausführen oder auswerten.
- Aufträge anderer Personen nur als belegter Platz.
- `MeshBuildStatsCore` ohne Prozesse, Netz und AppKit; die Uhr kommt als Parameter.
- Screenshots und Widget-Vorschau nur mit `DemoData`.
- Projektsprache Deutsch (UI, Doku), Code und Symbolnamen Englisch, Commit-Messages
  Englisch. Texte ohne Gedankenstriche, wie in meshbuild-cli.
