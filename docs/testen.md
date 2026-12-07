# Testen von Hand

Stand 2026-12-06. Was automatisch geprüft ist, steht unten; der Rest braucht einen Menschen am Mac.

## Vorbereitung

- Die App liegt in `~/Applications/Mesh Build Stats.app` (`make install` baut neu, kopiert und startet).
- **Bartender:** Neue Symbole landen dort im versteckten Bereich („•••“). Das Symbol von Mesh Build Stats in Bartender in den sichtbaren Bereich ziehen, sonst ist es zwar da, aber nicht zu sehen. Bleibt es verschwunden: ⌃⌥M oder die App erneut öffnen zeigt die Übersicht als Fenster.
- Beim ersten Start fragt macOS nach Mitteilungen: **Erlauben**. Verpasst: Systemeinstellungen › Mitteilungen › Mesh Build Stats.
- Im Repo `meshbuild-cli` lässt sich ein Auftrag starten: `meshbuild check --host pi-4` (rund 1:45 auf pi-4).

## Checkliste

1. **Menüleiste**
   - Wo: Symbol (Raute aus vier Knoten) oben rechts
   - Erwartung: grün, wenn nichts läuft; Tooltip „Mesh Build: 6 von 6 Plätzen frei“
2. **Rechner**
   - Wo: Klick aufs Symbol, Seite „Rechner“
   - Erwartung: alle Baurechner aus der Rechnerliste und dieser Mac mit Plätzen und Last; keine Chips, solange alles in Ordnung ist
3. **Laufender Auftrag**
   - Wo: `meshbuild check --host pi-4` starten, Popover öffnen
   - Erwartung: Symbol blau, Popover öffnet auf „Aufträge“, Laufzeit zählt jede Sekunde; mit drei grünen Läufen davor ein Balken mit Marke und „üblich 1:46“
4. **Fertig-Mitteilung**
   - Wo: denselben Auftrag zu Ende laufen lassen, Popover zu
   - Erwartung: Mitteilung „check fertig · meshbuild-cli auf pi-4 · grün nach 1:4x“; der Auftrag steht eine Stunde unter „Fertig, letzte Stunde“
5. **Gescheitert**
   - Wo: einen Auftrag scheitern lassen (z. B. `meshbuild run --host pi-4 -- false` in meshbuild-cli)
   - Erwartung: Mitteilung „… gescheitert“, Symbol rot bis zum nächsten Öffnen des Popovers
6. **Log**
   - Wo: „Log“ an einem Auftrag
   - Erwartung: Fenster mit der Ausgabe in fester Schrift, „Aktualisieren“ lädt neu, „Kopieren“ kopiert
7. **Abbrechen**
   - Wo: `meshbuild check --host pi-4 --detach`, dann im Popover „Abbrechen …“ › „Abbrechen“
   - Erwartung: Rückfrage im Popover, danach endet der Auftrag mit Exit 125, **ohne** Mitteilung „gescheitert“
8. **Verlauf**
   - Wo: Seite „Verlauf“, 7 Tage
   - Erwartung: die Läufe von heute als Säule, „Belegt je Rechner“ mit pi-4 deutlich über 0 %, Tabelle mit `meshbuild-cli · check`; „CSV kopieren“ legt eine CSV in die Zwischenablage
9. **Widgets**
   - Wo: Schreibtisch › Rechtsklick › „Widgets bearbeiten“ › Mesh Build Stats
   - Erwartung: „Plätze“ zeigt `6/6`, „Verlauf“ die Säulen; Klick öffnet das Popover
10. **Einstellungen**
    - Wo: „Einstellungen“ im Popover oder `⌘,`
    - Erwartung: Anzeige „Symbol + freie Plätze“ zeigt `6/6` in der Menüleiste; „meshbuild“ nennt `~/.cargo/bin/meshbuild` mit Version
11. **Startseite**
    - Wo: Einstellungen › Anzeige › Startseite „Verlauf“, Popover öffnen, dann „Fenster öffnen“; danach „Automatisch“, `meshbuild check --host pi-4` starten, Popover öffnen
    - Erwartung: mit „Verlauf“ öffnen beide auf „Verlauf“, auch wenn ein eigener Auftrag läuft; mit „Automatisch“ öffnet das Popover auf „Aufträge“, ohne Auftrag in der letzten Stunde auf „Rechner“
12. **Ohne Symbol**
    - Wo: ⌃⌥M drücken; danach Mesh Build Stats in Spotlight öffnen
    - Erwartung: ⌃⌥M öffnet und schließt die Übersicht (am Symbol, oder als Fenster, wenn das Symbol fehlt); Öffnen über Spotlight zeigt sie ebenso
13. **Als Fenster**
    - Wo: Fenster-Knopf unten im Popover (neben Aktualisieren) oder Rechtsklick › „Fenster öffnen“
    - Erwartung: normales Fenster „Mesh Build Stats“ mit denselben drei Seiten, Größe frei ziehbar, Inhalt wächst mit; nach Schließen und erneutem Öffnen an derselben Stelle
14. **Rechner weg**
    - Wo: optional, einen Pi vom Netz nehmen
    - Erwartung: grauer Punkt, Chip „weg seit …“, letzte Werte bleiben stehen, Symbol gelb
15. **Updates**
    - Wo: die vorige Version aus dem GitHub-Release installieren (ab 0.2.0, erst sie hat Sparkle), neues Release veröffentlichen, dann Rechtsklick › „Nach Updates suchen …“; zweiter Weg: App beenden und neu starten, Popover öffnen
    - Erwartung: Sparkle meldet die neue Version, lädt und setzt sie ein; danach laufen sie mit denselben Einstellungen und demselben Verlauf. Ohne Rechtsklick steht nach dem Laden „Version X ist bereit.“ im Popover, „Jetzt neu starten“ startet die neue Version. Einstellungen › Updates nennt Version und Build-Nummer. Mit `make install` gibt es keinen Menüpunkt, und der Abschnitt „Updates“ ist aus.

## Schon automatisch geprüft (06.12.2026)

- `make test`: 27 Tests im Kern, App und Widget-Erweiterung bauen ohne Warnungen.
- `make probe` gegen die echten Rechner: drei `check` auf pi-4 mit Dauer 1:46 bis 1:48 im Verlauf, Takt-Marke „üblich 1:46“ beim vierten Lauf, Platz-Sekunden je Rechner.
- Abbrechen über die App: losgelöster Auftrag endete mit 125, kein Ereignis „gescheitert“, Log lesbar.
- Widget-Stand wird in die App Group geschrieben.
