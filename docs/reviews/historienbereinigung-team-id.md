# Historienbereinigung vor der Veröffentlichung (Dezember 2026)

## Anlass

Das Build-Protokoll `p9-1-schritt-8-nachtrag-logs/uitests-import-logo-gruen.log` enthielt in Zeile 80 die
persönliche Apple-Team-ID als Teil des `application-identifier` der Testinstallation. Nach ADR-012 und E-16
wird die Team-ID nie versioniert, und die P9.1-Akzeptanzmatrix (Abschnitt zur Signing-Konfiguration) hält fest,
dass sie im Repository an keiner Stelle genannt wird. Diese Aussage traf vom 05.09.2026 an nicht mehr zu.

Die Team-ID ist kein Zugangsmittel und kein Geheimnis. Die Bereinigung erfolgte vorsorglich zur
Datenminimierung vor der ersten Veröffentlichung, nicht wegen einer Kompromittierung.

## Änderung

- In genau dieser einen Datei wurde in genau einer Zeile die Team-ID durch `<TEAM_ID>` ersetzt, und zwar in
  allen neun Commits, die die Datei enthalten. Alle übrigen Zeilen des Protokolls, alle anderen Dateien und
  alle Test- und Review-Ergebnisse sind unverändert.
- Autoren, Committer, Zeitstempel und Commit-Nachrichten sind unverändert. Commits vor dem 05.09.2026 behalten
  ihre Commit-IDs.
- Verfahren: `git filter-branch --index-filter`, das nur den Indexeintrag dieser Datei auf die bereinigte
  Fassung setzt. Danach wurde Commit für Commit geprüft, dass sich nur diese Datei unterscheidet, und in allen
  Objekten der bereinigten Historie nach der Team-ID gesucht (kein Treffer).
- Die bereinigte Historie wurde in das neue Repository `spending-tracker` übertragen. Die ursprüngliche
  Historie liegt nur in einem privaten Repository und in lokalen Sicherungen.

## Geänderte Commit-IDs

| Datum | bisher | neu | Commit |
|---|---|---|---|
| 05.09.2026 | `c0517cf` | `4466d78` | P9.1 Schritt 8: Sicherung mit Händlerlogos |
| 05.09.2026 | `156d155` | `a637440` | P9.1 Schritt 8: Logo-Importabschluss absichern |
| 05.09.2026 | `bcbc399` | `46c4704` | P9.1 Schritt 9: Händler-Schnellzugriffe |
| 05.09.2026 | `5c65132` | `d543ba8` | P9.1 Schritt 9: Determinismusnachweis präzisiert |
| 05.09.2026 | `34eaf30` | `4fbe871` | P9.1 Schritt 10: Händlerauswertung und Übersicht |
| 05.09.2026 | `847c351` | `ef4ee68` | P9.1 Schritt 10: UI-Nachweise präzisiert |
| 05.09.2026 | `57d6e3f` | `f0f9d07` | P9.1 Schritt 11: Abschlussmessung und Dokumentation |
| 06.09.2026 | `d63d030` | `a911eab` | P9.1 Schritt 11: Geräteprüfungen dokumentiert |
| 06.09.2026 | `ff81984` | `d5c366e` | P9.1 Stopp E: Codex-Befunde B-1 bis B-6 behoben |

Die folgenden Dokumente nennen bisherige Commit-IDs und bleiben als zeitgebundene Nachweise unverändert; die
Tabelle ordnet sie den neuen IDs zu: `docs/reviews/p9-1-schritt-9-kurzplan.md`,
`docs/reviews/p9-1-schritt-10-kurzplan.md`, `docs/reviews/p9-1-schritt-10-replan.md`,
`docs/reviews/p9-1-schritt-10-nachtrag-logs/t34-stopp-d-fehlschlag.log`, `docs/reviews/p9-1-schritt-11-kurzplan.md`,
`docs/reviews/p9-1-schritt-11-phase2-protokoll.md`, `docs/reviews/p9-1-stopp-e-codex-nachbesserung.md` und
`docs/testing/README.md`.
