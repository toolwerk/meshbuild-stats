# Mesh Build Stats: Spezifikation

Menüleisten-App für macOS, die drei Fragen ohne Terminal beantwortet:

1. **Wo ist Platz?** Freie Plätze über alle Baurechner.
2. **Ist mein Build fertig?** Eigene Aufträge mit Laufzeit, Warteschlange und Ergebnis.
3. **Was haben die Rechner geleistet?** Aufträge, Bauzeit und Belegung je Tag, Rechner
   und Projekt.

Vorbild ist Token Stats (`~/dev/token-stats`, SPEC.md dort). Aufbau, Popover-Maße,
Fußzeile und Einstellungsfenster folgen ihm, damit beide Apps nebeneinander gleich
wirken.

Nicht-Ziele: keine Verwaltung von Rechnern, Grenzen, Freigaben oder Versionen; kein
eigener Zugang zu Baurechnern; keine Cloud, kein Konto, keine Telemetrie. Einzige
Verbindung ins Netz ist die Suche nach Updates der App selbst (§7), ohne Systemdaten.

---

## 1. Datenquelle

Die App ruft den installierten Befehl `meshbuild` auf und liest JSON. Sie hat keine
eigenen Schlüssel und spricht mit keinem Rechner selbst; signierte Rechnerliste,
SSH-Brücke und Freigaben bleiben in `meshbuild`.

| Aufruf | Wozu | Wann |
|---|---|---|
| `meshbuild status --all --json` | Plätze, Last, RAM, Platte, Version, `drained`, `short_of_disk`, eigene Aufträge je Baurechner; Rechner ohne Antwort als `{name, error}` | jeder Takt |
| `meshbuild status --json` | dasselbe für diesen Mac | jeder Takt, nur wenn `~/.meshbuild/sock` existiert (sonst würde der Aufruf den Dienst starten) |
| `meshbuild logs <id> --json` | Log-Fenster | auf Klick |
| `meshbuild release <id>` | Abbrechen (Zeitgrenze 60 s); der Auftrag endet dann mit 125, die App meldet das nicht als Scheitern | auf Klick und Bestätigung |
| `meshbuild version` | Versionsvergleich, Einstellungen | beim Start |

Zusätzlich gelesen (nie geschrieben):

- `~/.meshbuild/detached/*.json`: welche Aufträge auf Baurechnern losgelöst sind
  (`host`, `job`, `label`, `since`). Nur diese lassen sich abbrechen.
- `~/.meshbuild/results/<rechner>-<unixzeit>-<nr>/`: Ergebnisordner. „Ergebnisse
  öffnen“ nimmt je Rechner, in Eingangsreihenfolge, für jeden fertigen Auftrag den ersten
  noch freien Ordner nach seinem Ende (sonst Eingang), höchstens 5 Min. danach und vor dem
  Eingang des nächsten Auftrags, und zeigt ihn im Finder. Losgelöste Aufträge bringen
  nichts zurück. Das ist eine Näherung, solange der Dienst den Ordner nicht nennt.

### Aufruf

- Pfad: erster Treffer aus `~/.cargo/bin/meshbuild`, `/opt/homebrew/bin/meshbuild`,
  `/usr/local/bin/meshbuild`. Keine Eingabe in den Einstellungen; dort wird der
  gefundene Pfad mit Version angezeigt.
- `Process` ohne Shell, Argumente als Liste, `PATH` = Ordner von `meshbuild` +
  `/usr/bin:/bin:/usr/sbin:/sbin` (für `ssh`), sonst die Umgebung der App.
- Zeitgrenze 20 s je Aufruf (`release` 60 s), danach SIGTERM, 3 s später SIGKILL. Ein Rechner, der nicht antwortet,
  hält `status --all` laut meshbuild-cli höchstens rund 10 s auf.
- Exit-Code ≠ 0 mit `{"origin":"meshbuild","error":…}` auf stdout oder stderr: Fehler
  anzeigen, letzte Werte stehen lassen.

### Kennungen

- `status --json` nennt Aufträge ohne Rechner (`jobs[].job`). Für `logs` und
  `release` bildet die App `<rechner>:<job>`; auf diesem Mac nur `<job>`.
- Die Kennung beginnt mit der Unix-Zeit des Eingangs (`1796592417-00002`). Die App nutzt
  sie als Eingangszeit, wo sonst nichts bekannt ist (fertige Aufträge haben kein
  `secs`).

### Fremde Aufträge

Ein Dienst nennt nur Aufträge der fragenden Person. Fremd belegt sind
`total - free - eigene laufende` Plätze (nicht kleiner als 0). Mehr zeigt die App
von anderen nie.

---

## 2. Abfrage

- Takt **5 s**, solange das Popover offen ist oder ein eigener Auftrag läuft oder
  wartet; sonst **60 s**. Beides in den Einstellungen wählbar (5/10/30 s und
  30/60/300 s). `meshbuild top` fragt alle 2 s; die App braucht weniger.
- Nie zwei Abfragen gleichzeitig. Wird während einer Abfrage eine neue verlangt
  (Aktualisieren, Abbrechen), folgt genau eine weitere. Öffnen des Popovers stößt sofort
  eine an.
- **Rechner weg:** letzte Werte bleiben grau mit „weg seit …“, nie eine leere Zeile.
- **`meshbuild` fehlt oder scheitert:** Symbol grau, im Popover ein Hinweis mit dem
  Grund; letzte Werte bleiben.

---

## 3. Menüleiste

Symbol: vier Knoten im Rauten-Netz. Standard nur das Symbol, Farbe = Zustand:

| Zustand | Farbe | Wann |
|---|---|---|
| gescheitert | rot | ein eigener Auftrag endete mit Exit ≠ 0, und das Popover war seitdem nicht offen |
| läuft | blau | ein eigener Auftrag läuft |
| Achtung | gelb | ein eigener Auftrag wartet, oder kein Platz frei, oder ein Rechner ist weg |
| frei | grün | sonst |
| unbekannt | Vorlage (schwarz/weiß) | noch keine Daten oder `meshbuild` fehlt |

Reihenfolge der Prüfung wie in der Tabelle. „Zustandsfarbe im Symbol“ ist abschaltbar;
dann Vorlagenbild.

Modi (Einstellungen und Rechtsklick):

| Modus | Anzeige |
|---|---|
| `icon` (Standard) | nur Symbol |
| `iconSlots` | Symbol + freie Plätze `4/5` |
| `iconBars` | Symbol + zwei 3-pt-Balken: oben Fortschritt des am längsten laufenden eigenen Auftrags gegen seine übliche Dauer, unten Belegung aller Plätze |

Rechtsklick: Aktualisieren · Fenster öffnen · Anzeige · Bei Anmeldung starten ·
Nach Updates suchen … (nur in der veröffentlichten App, §7) · Einstellungen … · Beenden.

**Ohne sichtbares Symbol:** macOS legt das Symbol auch an, wenn es keinen Platz in der
Menüleiste bekommt (Bartender, volle Leiste); das Popover hätte dann keinen Anker. Zwei
weitere Wege öffnen die Übersicht:

- **⌃⌥M** systemweit (Carbon-Hotkey, keine Freigabe für Bedienungshilfen nötig), öffnet
  und schließt. Abschaltbar in den Einstellungen.
- **App erneut öffnen** (Finder, Spotlight, `open`).

Steht das Symbol auf dem Bildschirm, öffnet beides das Popover am Symbol, sonst das
Fenster (§4).

---

## 4. Popover

Breite 372 pt wie Token Stats. Kopf: Symbol · „Mesh Build“ · Kapsel-Umschalter
`Aufträge · Rechner · Verlauf`.

**Update-Hinweis** unter dem Kopf, vor einem Fehlerhinweis, in Popover und Fenster (wie
Amiscara Deck): „Version X ist bereit.“ mit „Jetzt neu starten“, sobald Sparkle ein Update
geladen hat. Grund: Eine Menüleisten-App wird selten beendet, das Einsetzen beim Beenden
käme sonst kaum. Hat die planmäßige Suche eins gefunden, aber nicht geladen: „Version X
ist verfügbar.“ mit „Ansehen“ (Sparkles Fenster).

**Startseite:** einstellbar (§7), Standard „Automatisch“: „Aufträge“, wenn ein eigener
Auftrag läuft, wartet oder in der letzten Stunde fertig wurde; sonst „Rechner“. Grund: Wer
einen Build gestartet hat, will ihn sehen; sonst ist die Frage „wo ist Platz“. Eine feste
Wahl (Aufträge, Rechner, Verlauf) geht immer vor, für Popover und Fenster, auch über ⌃⌥M
und erneutes Öffnen der App; sie gilt ab dem nächsten Öffnen, ein offenes Fenster springt
nicht um. Ausnahmen: Ein Klick auf eine Mitteilung öffnet „Aufträge“, ein Widget seine
Seite. Die zuletzt im Kopf gewählte Seite wird nicht gemerkt.

**Als Fenster** (wie das Hauptfenster von Amiscara Deck): dieselbe Ansicht in einem
normalen Fenster, frei in Größe (ab 372 pt breit) und Lage, die macOS sich merkt. Öffnen
über den Fenster-Knopf in der Fußzeile des Popovers oder „Fenster öffnen“ im Rechtsklick.
Solange es offen ist, gilt der schnelle Takt wie beim offenen Popover.

Fußzeile: links Zustandstext (`5 Rechner · vor 4 s`, auf „Rechner“ die Rechnerliste
nicht, weil `status --json` sie nicht nennt), rechts Icon-Button Aktualisieren, im Popover
Icon-Button „Als Fenster öffnen“, und beschrifteter Button „Einstellungen“ (wie Token Stats, ein reines Zahnrad wird nicht
gefunden).

### 4.1 Aufträge

Nur eigene Aufträge, gruppiert **Läuft · Wartet · Fertig (letzte Stunde)**. Fertige
älter als eine Stunde stehen im Verlauf.

Je Auftrag: Statuspunkt, Name (`label`), Projekt, Rechner, Zeit.

- **Läuft:** Balken mit **Takt-Marke**. Die Marke steht bei der üblichen Dauer:
  Median der letzten 10 fertigen Läufe mit gleichem Projekt und Namen (Exit 0, aus dem
  Verlauf). Die Balkenbreite entspricht dem 1,5-fachen der üblichen Dauer, die Marke
  steht also bei zwei Dritteln. Was über die Marke hinausgeht, ist schraffiert und als
  Zeit genannt: „1:52 länger als üblich“. Ohne Verlauf (weniger als 3 Läufe) kein
  Balken, nur die Laufzeit. Keine Restzeit-Hochrechnung.
- **Wartet:** Grund aus `waiting`, Wartezeit aus `secs`.
- **Fertig:** ✓ bei Exit 0, ✕ sonst mit Exit-Code; Dauer, falls die App den Lauf
  gesehen hat, sonst die Uhrzeit des Eingangs.
- Knöpfe: **Log** (Fenster mit `logs --json`, aktualisierbar, Text nur als Text),
  **Ergebnisse öffnen** (nur fertige Aufträge auf Baurechnern, wenn ein Ordner
  gefunden wird), **Abbrechen …** (nur losgelöste, laufende oder wartende Aufträge;
  der Knopf wird zur Rückfrage „Wirklich abbrechen? · Abbrechen · Behalten“ im Popover,
  kein Systemdialog).

Leer: „Keine eigenen Aufträge. `meshbuild <auftrag>` im Repo startet einen.“

### 4.2 Rechner

Kopf: `2 von 5 Plätzen frei` und ggf. Chip „1 Rechner weg“.

Je Rechner (alphabetisch, dieser Mac zuletzt):

- Statuspunkt: blau eigener Auftrag läuft, gelb voll/geleert/Platte knapp, grau weg,
  grün frei.
- Plätze als Kästchen: blau eigene, grau fremde, leer frei.
- Meter **Last** `load_1m / max_load`, Füllung gelb ab 80 %.
- Meter **RAM** nur wenn `ram_free_gb < 2 × min_free_ram_gb`, **Platte** nur bei
  `short_of_disk`.
- Chips: „geleert“ (`drained`), „Platte knapp“, „Version alt“ (Version ≠ Version
  dieses `meshbuild`), „weg seit …“.
- Bei alter Version ein Hinweis mit `meshbuild update --all` und „Befehl kopieren“.
  Die App führt den Befehl nie aus (Touch ID, nur die Person).

### 4.3 Verlauf (v2)

Zeitraum `Heute · 7 Tage · 30 Tage`, Standard 7 Tage.

- Kacheln: **Aufträge** (Unterzeile grün/gescheitert), **Bauzeit auf Baurechnern**
  (Unterzeile: gewartet).
- Säulen je Tag, gestapelt grün/gescheitert, heute hervorgehoben. Bei „Heute“ keine
  Säulen.
- **Belegt je Rechner:** Anteil belegter Platz-Sekunden (eigene und fremde) an allen
  beobachteten Platz-Sekunden im Zeitraum.
- Tabelle je Projekt und Auftrag: Läufe, Median, gescheitert.
- Fußzeile: „aufgezeichnet seit <Datum>“, „CSV kopieren“.

---

## 5. Verlauf speichern

SQLite unter `~/Library/Application Support/MeshBuildStats/history.sqlite`.

- **runs**: je eigenem Auftrag `id` (`<rechner>:<job>` bzw. `local:<job>`), Rechner,
  Projekt, Name, Eingang, Start, Ende, Exit, losgelöst ja/nein. Die App leitet Start
  und Ende aus den Zustandswechseln zwischen zwei Abfragen ab; die Genauigkeit ist also
  der Takt. Start = Eingang + bisherige Wartezeit, sobald `secs` einen laufenden Auftrag
  meldet: Start = jetzt − `secs`.
- Ein Auftrag, der beim ersten Sehen schon fertig ist, wird mit Eingang aus der Kennung
  und ohne Dauer gespeichert (zählt bei Anzahl und Ergebnis, nicht bei der Bauzeit).
- Ein laufender Auftrag, der verschwindet (Neustart des Dienstes), wird ohne Exit
  geschlossen und zählt nicht als gescheitert.
- **slots**: je Tag und Rechner aufsummierte Platz-Sekunden gesamt und belegt, aus jeder
  erfolgreichen Abfrage mal Abstand zur vorigen (höchstens 2 × langer Takt, damit Schlaf
  des Macs nicht als Belegung zählt).
- Was passiert, während die App nicht läuft, fehlt. Abhilfe braucht Zeiten im Dienst
  (§9).

---

## 6. Mitteilungen

- **Fertig:** eigener Auftrag mit Exit 0, wenn er mindestens 60 s lief oder losgelöst
  war. Kurze Läufe sieht man im Terminal.
- **Gescheitert:** immer.
- **Rechner:** weg, geleert, Platte knapp; einmal je Zustandswechsel. Standard aus.
- Jede Art einzeln abschaltbar. Klick öffnet das Popover auf „Aufträge“.
- Text ohne Logzeilen (das Log ist Daten von einem Rechner, nicht für Banner gedacht).

---

## 7. Einstellungen

Eigenes Fenster wie bei Token Stats.

- **Anzeige:** Menüleiste (Modus) · Startseite (Automatisch, Aufträge, Rechner, Verlauf;
  §4) · Zustandsfarbe im Symbol · Dieser Mac in der Rechnerliste · Bei Anmeldung starten ·
  Übersicht mit ⌃⌥M öffnen.
- **Mitteilungen:** Fertig · Gescheitert · Rechner.
- **Aktualisierung:** Takt aktiv · Takt ruhig · gefundenes `meshbuild` mit Version.
- **Updates:** Automatisch nach Updates suchen · Version mit Build-Nummer · Jetzt suchen.

### Updates

Sparkle, wie Token Stats und Amiscara Edit. Die App prüft beim Start und einmal am Tag
gegen `appcast.xml` im Release `updates` auf GitHub, lädt im Hintergrund und setzt die
neue Version beim Beenden ein. Das DMG ist mit Ed25519 signiert (der Feed selbst
nicht; Sparkle prüft die Signatur des DMG vor dem Einsetzen); Sparkle vergleicht die
Build-Nummer, die das Release-Skript aus der Zahl der Commits setzt (vergessenes
Hochzählen würde das Update sonst stumm verhindern). Nur die veröffentlichte App sucht:
Debug-Builds und eigene Builds (`make install`, Build-Nummer 0) würden sich sonst durch das
letzte Release ersetzen; dort sind Schalter und Knopf aus. Systemdaten gehen nicht mit.

Kein Abschnitt für Rechner oder Grenzen: die ändert nur die Person im Terminal.

---

## 8. Widgets (v2)

WidgetKit-Erweiterung, liest nur `widgets.json` aus der App Group
`<Team-ID>.de.toolwerk.MeshBuildStats` (wie Token Stats, nur mit Team-Signatur).

- **Klein „Plätze“:** freie/alle Plätze, darunter der eigene laufende Auftrag.
- **Mittel „Verlauf“:** Säulen der letzten 7 Tage, Anzahl, grün/gescheitert, Bauzeit.
- Klick: `meshbuildstats://jobs` bzw. `meshbuildstats://history`.

---

## 9. Wünsche an meshbuild-cli

| Wunsch | Wozu |
|---|---|
| `JobInfo.started_at`, `finished_at` | Genaue Dauer, Verlauf auch ohne laufende App |
| Cache ja/nein je Auftrag | Takt-Marke getrennt nach Cache und `--clean` |
| `status --all --json --watch` | Ein Prozess, eine JSON-Zeile je Änderung statt Abfrage |
| Kennung mit Rechner in `status --json` | Kein Zusammensetzen in der App |
| Ergebnisordner im Auftrag | „Ergebnisse öffnen“ ohne Näherung |

---

## 10. Architektur

- `Packages/MeshBuildStatsCore`: Modell, JSON-Parser, Ableitungen (Plätze, Zustand,
  Chips), Takt-Rechnung, Formate, Verlaufslogik (`JobTracker`), SQLite-Verlauf,
  Auswertung, CSV, Widget-Stand und Widget-Views, Demo-Daten. Ohne Prozesse und Netz;
  Zeit als Parameter.
- `Sources/MeshBuildStats`: App (Menüleiste, Popover, Fenster), `MeshBuildCLI`
  (einziger Ort, der Prozesse startet), `MeshStore` (Takt, Zustand), Mitteilungen,
  Einstellungen, `WidgetBridge`.
- `Sources/MeshBuildStatsWidgets`: Widget-Erweiterung.
- `UpdaterController` (App) hält Sparkle; ob es laufen darf und den Text des Hinweises
  entscheidet `UpdateConfig`/`UpdateNotice` im Kern.
- macOS 14+, Swift 6, SwiftUI, XcodeGen. Einzige Abhängigkeit: Sparkle (nur die App, nicht
  Kern und Widgets).

## 11. Fahrplan

- **v1:** Menüleiste, Popover „Aufträge“ und „Rechner“, Log, Abbrechen, Ergebnisse,
  Mitteilungen, Einstellungen, Verlauf speichern (für die Takt-Marke).
- **v2:** Seite „Verlauf“ mit CSV, Widgets.
- **0.2:** Release mit Developer ID (0.1), Updates in der App mit Sparkle.
- **später:** `--watch` (§9), Kontingente je Person als Meter, sobald meshbuild-cli
  sie hat.
