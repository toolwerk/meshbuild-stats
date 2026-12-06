# meshbuild-stats - Projektregeln

## Plattform

@../../_shared/platform-ios.md

## Zweck

Menüleisten-App für macOS, die zeigt, welche Mesh-Build-Baurechner frei sind, wo die
eigenen Aufträge laufen und wann sie fertig sind, dazu einen Verlauf. Gebaut nach dem
Muster von Token Stats (`~/dev/token-stats`).

Konzept und Mockups: https://claude.ai/artifact/SHz2WFT83GcASgvMhcgNEb
Verbindliche Beschreibung mit Begründungen: [SPEC.md](SPEC.md). Vor Änderungen lesen.

## Setup & Start

- `make build` · `make run` · `make test` (XcodeGen erzeugt `MeshBuildStats.xcodeproj`
  aus `project.yml`; das Projekt ist nicht eingecheckt).
- Kern allein: `cd Packages/MeshBuildStatsCore && swift test`.
- Demo ohne echte Rechner (nur Debug): `MESHBUILDSTATS_DEMO=1` beim Start setzen,
  z. B. `make demo`.
- Braucht ein installiertes `meshbuild` (`~/.cargo/bin`, siehe `meshbuild-cli`).

## Deploy

- Noch kein Release-Weg. Bis dahin `make build` und die App aus `build/` starten.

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
