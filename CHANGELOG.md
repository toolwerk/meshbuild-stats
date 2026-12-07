# Changelog

Versionen nach [Semantic Versioning](https://semver.org/lang/de/). Jede Version hat hier
einen Abschnitt `## X.Y.Z`; der Workflow `release.yml` übernimmt ihn als Text des
GitHub-Releases.

## 0.2.0

- Neue Einstellung „Startseite“: Übersicht und Fenster gehen wahlweise immer mit „Aufträge“, „Rechner“ oder „Verlauf“ auf. „Automatisch“ bleibt der Standard.
- Updates in der App: Sie sucht beim Start und einmal am Tag nach einer neuen Version, lädt sie im Hintergrund und setzt sie beim Beenden ein. Ein geladenes Update steht in der Übersicht mit „Jetzt neu starten“. Rechtsklick › „Nach Updates suchen …“, Schalter in den Einstellungen. Diese Version einmal von Hand installieren, danach aktualisiert sie sich selbst.

## 0.1.1

- Die App im DMG trägt jetzt selbst das Ticket der Notarisierung. Nach dem Kopieren nach Programme startet sie auch ohne Netz.

## 0.1.0

Erste Version.

- Menüleisten-Symbol in Zustandsfarbe (frei, läuft, wartet oder voll, gescheitert), wahlweise mit freien Plätzen oder Mini-Balken.
- Übersicht mit drei Seiten: Aufträge mit Takt-Marke bei der üblichen Dauer, Rechner mit Plätzen, Last und Hinweisen, Verlauf mit Säulen je Tag, Belegung je Rechner und Median je Auftrag.
- Log-Fenster, Ergebnisse öffnen, losgelöste Aufträge nach Rückfrage abbrechen.
- Mitteilungen bei fertig und gescheitert, wahlweise bei Rechner weg.
- CSV des Verlaufs, Widgets für Plätze und Verlauf.
- Übersicht auch als eigenes Fenster, über ⌃⌥M und durch erneutes Öffnen der App, falls das Symbol in der Menüleiste fehlt.
