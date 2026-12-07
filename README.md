# Mesh Build Stats

Menüleisten-App für macOS zu [Mesh Build](https://github.com/toolwerk/meshbuild-cli):
welche Baurechner frei sind, wo deine Aufträge laufen und wann sie fertig sind, dazu
ein Verlauf mit Aufträgen, Bauzeit und Belegung je Rechner.

Die App spricht mit keinem Baurechner selbst. Sie liest, was das installierte
`meshbuild` per `status --all --json` meldet, und hat keine eigenen Schlüssel.

Spezifikation: [SPEC.md](SPEC.md)

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="screenshots/jobs-dark.png">
    <img src="screenshots/jobs-light.png" width="372" alt="Popover Aufträge mit Takt-Marke">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="screenshots/hosts-dark.png">
    <img src="screenshots/hosts-light.png" width="372" alt="Popover Rechner mit Plätzen, Last und Hinweisen">
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="screenshots/history-dark.png">
    <img src="screenshots/history-light.png" width="372" alt="Popover Verlauf mit Säulen je Tag, Belegung je Rechner und Median je Auftrag">
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="screenshots/widgets-dark.png">
    <img src="screenshots/widgets-light.png" width="560" alt="Widgets Plätze und Verlauf">
  </picture>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="screenshots/menubar-dark.png">
    <img src="screenshots/menubar-light.png" width="350" alt="Menüleisten-Symbol in drei Modi">
  </picture>
</p>

<sub>Alle Werte in den Bildern sind Demo-Werte.</sub>

## Funktionen

- **Symbol in der Menüleiste** in Zustandsfarbe: grün frei, blau eigener Auftrag läuft,
  gelb wartet oder voll, rot gescheitert. Wahlweise mit freien Plätzen (`4/5`) oder
  Mini-Balken.
- **Als Fenster:** die Übersicht auch als normales Fenster, frei in Größe und Lage
  (Fenster-Knopf im Popover oder „Fenster öffnen“ im Rechtsklick).
- **⌃⌥M** oder erneutes Öffnen der App zeigt die Übersicht, auch wenn das Symbol in der
  Menüleiste fehlt (z. B. von Bartender verschluckt), dann als Fenster.
- **Aufträge:** eigene Aufträge auf allen Rechnern und diesem Mac. Laufende mit
  Takt-Marke bei der üblichen Dauer; Log, Ergebnisse öffnen, losgelöste abbrechen.
- **Rechner:** Plätze (eigene, fremde, freie), Last, RAM, Platte, Version, geleert,
  weg seit.
- **Verlauf:** Aufträge je Tag, Bauzeit, Belegung je Rechner, Median je Auftrag,
  CSV kopieren.
- **Mitteilungen** bei fertig und gescheitert, wahlweise bei Rechner weg.
- **Widgets** für Plätze und Verlauf.
- **Updates:** Die veröffentlichte App sucht beim Start und einmal am Tag nach einer neuen
  Version, lädt sie im Hintergrund und setzt sie beim Beenden ein; bis dahin steht in der
  Übersicht „Version X ist bereit“ mit „Jetzt neu starten“.

## Voraussetzungen

- macOS 14 oder neuer
- `meshbuild` installiert (`~/.cargo/bin`, siehe meshbuild-cli), Rechnerliste
  eingerichtet
- Bauen: Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## Bauen

```bash
make install    # Release-Build nach ~/Applications und starten
make build      # Debug-Build nach build/
make run        # bauen und starten
make test       # Tests des Kerns (swift test) und App-Build
make demo       # mit Demo-Daten starten, ohne meshbuild (nur Debug)
make probe      # eine echte Abfrage, Stand als Text (nur Debug)
make screenshots # README-Bilder aus Demo-Daten
```

Debug-Builds signiert das Makefile mit einem „Apple Development“-Zertifikat aus dem
Schlüsselbund, falls vorhanden, sonst ad hoc. Nur mit Team-Signatur bekommen die
Widgets Daten (App Group `<Team-ID>.de.toolwerk.MeshBuildStats`).

## Was die App liest, schreibt und aufruft

- Ruft auf: `meshbuild status --all --json`, `meshbuild status --json` (nur wenn der
  Dienst auf diesem Mac läuft), `meshbuild logs --json`, `meshbuild version`, und nach
  Bestätigung `meshbuild release` für eigene losgelöste Aufträge.
- Liest: `~/.meshbuild/sock` (läuft der Dienst?), `~/.meshbuild/detached/*.json`,
  Ordnernamen unter `~/.meshbuild/results/`.
- Schreibt: nur `~/Library/Application Support/MeshBuildStats/` (Verlauf) und die
  Einstellungen.
- Netz: nur Sparkle in der veröffentlichten App, für den Update-Feed und das DMG im
  Release auf GitHub; ohne Systemdaten.
- Nie: `approve`, `update`, `hostlist`, `host`, `init`. Befehle, die Touch ID brauchen,
  zeigt die App nur zum Kopieren.

Test von Hand: [docs/testen.md](docs/testen.md).

## Deploy

`make install` für diesen Mac. Zum Weitergeben baut GitHub zu jedem Tag `vX.Y.Z` ein mit
Developer ID signiertes, notarisiertes DMG und hängt es an das Release (Ablauf in
[docs/release.md](docs/release.md), Änderungen in [CHANGELOG.md](CHANGELOG.md)). Installierte
Apps finden die neue Version selbst (Sparkle, Feed im Release `updates`).
