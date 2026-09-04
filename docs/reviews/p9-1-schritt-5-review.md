# P9.1 Schritt 5 – Ersteinrichtung entfällt: Review-Dokumentation

## Auftrag

Unabhängiger, ausschließlich lesender Opus-Review von P9.1 Schritt 5, Paket B (automatische
Ersteinrichtung mit Standardkategorien + markiertem „Bar", Entfernung des Einrichtungsbildschirms,
Start/Retry-Verhalten, Fehlerpfad-Test), gemäß `CLAUDE.md` §8 und `docs/reviews/p9-1-akzeptanzmatrix.md`.
Prüffokus: atomare automatische Einrichtung (Standardkategorien + „Bar"), Bestands-No-op ohne
Backfill, später Init-Fehler + Retry + Reentrancy, Veröffentlichung der Repositories +
Hintergrund-Task-Starts, Beweiskraft von T-19/T-25/T-36/T-45/T-46 sowie angepassten UI-Tests,
notwendige Dokumentation/Scope/Beweisgrenzen. Ausdrücklich **nicht** Gegenstand: erneute Prüfung von
Schritt 4 oder des Gesamtprojekts, kein routinemäßiger vollständiger `pruefen.sh`-Lauf durch Opus.

## Geprüfter Stand

- Basis-Commit (Paket A, bereits APPROVED): `41be0c6` „P9.1 Schritt 5A: Standardmarkierung bei der
  Einrichtung vorbereiten".
- Geprüfter Diff: vollständiger, zum Prüfzeitpunkt uncommitteter Arbeitsbaum von Paket B gegen
  `41be0c6` (siehe `git diff 41be0c6`, 20 Dateien, +594/-526 Zeilen; zusätzlich zwei neue, zum
  Prüfzeitpunkt untracked Dateien: `AusgabenUITests/AppStartUITests.swift`,
  `Tests/AusgabenPersistenzTests/UpdateFaehigkeitTests.swift`).
- Kontext: `docs/reviews/p9-1-akzeptanzmatrix.md`, `docs/reviews/p9-1-schritt-5-kurzplan.md`,
  Rohlogs aus der ersten Nachweisrunde.

## Hinweis zur Review-Historie von Paket B

Paket B wurde zweimal gegengeprüft. Eine **erste** Runde (vor dieser Dokumentation entstanden, ihre
einzelnen Befunde sind nicht mehr gesondert archiviert) betraf Startreihenfolge und
Wiedereintrittssperre der Initialisierung und führte zur heutigen Umsetzung in
`AusgabenApp.initialisieren()` (vollständiger fehlbarer Setup-Abschluss vor Veröffentlichung,
synchrone `initialisierungLaeuft`-Prüfung/Setzung vor dem ersten `await`, `defer`-Reset). Diese
Runde ist im Code, nicht in einem separaten Dokument nachvollziehbar. Der **Erstbefund** unten ist
die **zweite** Runde (UI-Test-Präzision, Fixture-Vollständigkeit, Baseline-Nachweis) und der einzige,
für den dieses Dokument die vollständige Befund-/Nachbesserungs-/Nachprüfungskette führt.

## Erstbefund: REVISION_REQUIRED

Drei blockierende, sieben nicht blockierende Befunde. Zusammengefasst (Wortlaut aus der Review-Sitzung,
vom Hauptagenten für dieses Dokument zusammengefasst):

**Blockierend:**
- **B-1**: `ErfassungDetailUITests.swift`s `starteAppMitZahlungsquelle` referenziert noch die
  entfernten `einrichtung.*`-Accessibility-Identifier des gelöschten Einrichtungsbildschirms – der
  Test kann so nicht mehr funktionieren.
- **B-2**: Für die meisten `AusgabenUITests`-Klassen existierte kein Ausführungsnachweis nach den
  Schritt-5-Änderungen (nur die explizit im Auftrag genannten Klassen wurden belegt) – die Wirkung
  der automatischen „Bar"-Zeile und der entfernten Einrichtung auf die übrigen UI-Testklassen war
  ungeprüft.
- **B-3**: `docs/testing/README.md` beschrieb für `AppStartUITests` einen nicht existierenden
  Zähl-Mechanismus über einen Identifier `stammdaten.zahlungsquelle.standard` – die tatsächliche
  Implementierung arbeitet über Label-Vergleich.

**Nicht blockierend (N-1 bis N-7):**
- N-1: `p9-1-schritt-5-kurzplan.md`s Statuskopf/Paket-B-Abschnitt behauptete noch „nicht freigegeben".
- N-2: Der Retry-Test-Docstring beanspruchte fälschlich, „genau einen Durchlauf" bzw. Schutz gegen
  doppelten Durchlauf zu belegen – das leistet der Test nicht.
- N-3: Ein Kommentar in `AusgabenApp.swift` behauptete fälschlich, das Öffnen des Containers sei ein
  Suspension Point.
- N-4: `AppStartUITests.swift`s Docstrings beanspruchten mehr Beweiskraft (Reentrancy-Lock,
  Hintergrund-Lauf-Anzahl, Persistenz über Neustart) als die Tests tatsächlich liefern.
- N-5: `UpdateFaehigkeitTests.swift` sprach von „Schließt den Container", tatsächlich passiert das
  nur implizit über ARC/Scope-Ende.
- N-6: Ein `@Test`-Titel/Kommentar in `ErsteinrichtungAbschlussPersistenzTests.swift` referenzierte
  noch die gelöschte `EinrichtungUITests.swift`.
- N-7: Fehlende historische Anmerkungen in zwei Dokumentationsdateien zum entfallenen
  Einrichtungsbildschirm.

## Vorgenommene Nachbesserungen (gebündelt, ein Zyklus)

**B-1**: `ErfassungDetailUITests.swift`s `starteAppMitZahlungsquelle` vollständig auf den
Verwaltungs-UI-Anlegeweg umgestellt (analog `StandardZahlungsquelleUITests.legeZahlungsquellenAn`),
neuer `scrolleBisSichtbar`-Helper in der Datei ergänzt.

**B-2**: Vollständiger `AusgabenUITests`-Lauf mehrfach ausgeführt (siehe
`docs/reviews/p9-1-schritt-5-nachtrag-logs/INDEX.md`, Abschnitt „Zweite, gründlichere UI-Testrunde“).
Dabei zusätzlich zu B-1 gefunden und behoben:
- Lazy-List-Scroll-Lücke: Die neue automatische „Bar“-Zeile verschiebt Zeilen unterhalb ihrer
  Position aus dem sichtbaren Bereich – Scroll-Ausweich ergänzt in `RegelnUITests.swift`
  (`oeffneRegeln`), `PapierkorbUITests.swift` und `ErfassungDetailUITests.swift` (jeweils eigene
  `oeffnePapierkorb`), sowie zusätzlich in `VerwaltungUITests.swift`,
  `StandardZahlungsquelleUITests.swift` und `SicherungImportUITests.swift` (Scroll-Ausweich beim
  Anlegen neuer Zahlungsquellen).
- Fehlende `UI_TESTS_AUTOFOKUS_DEAKTIVIERT`-Variable (bereits als Ursache aus
  `WiederholungErzeugungAppStartUITests` bekannt) in drei weiteren `RegelnUITests`-Tests ergänzt.
- Nach diesen Fixes zeigte ein zweiter vollständiger 82-Test-Lauf weiterhin verstreute Fehlschläge
  (43 von 82), die sich durch gezielte kleinere Batch-Läufe (gleiches Kompilat) als **nicht
  reproduzierbar außerhalb eines durchgehenden ~27-minütigen Volllaufs** erwiesen – siehe
  `p9-1-schritt-5-nachtrag-logs/INDEX.md` für die vollständige, evidenzbasierte Herleitung. Alle
  betroffenen Klassen liefen in vier kleineren Batches vollständig grün (`batch1`–`batch3`,
  `regeln-nach-fixes`), mit exakt zwei dokumentierten Ausnahmen (siehe unten).
- Zwei verbleibende Einzelbefunde, beide diagnostiziert und **nicht Teil dieser Nachbesserung**,
  weil außerhalb des freigegebenen Schritt-5-Scopes bzw. nicht als Code-Fehler in Schritt-5-Dateien
  reproduzierbar:
  1. `RegelnUITests.testVergangeneTermineNacherzeugenErstelltTatsaechlichAusgabenInDerVergangenheit` –
     vorbestehender, kalenderdatumsabhängiger Mangel in P8-Testlogik (Filter „Aktueller Monat"
     verdeckt eine im Vormonat nacherzeugte Ausgabe, wenn der Testlauf vor dem 15. des Monats
     stattfindet). In dieser Sitzung nicht verändert, keine der beteiligten Dateien Teil des
     Schritt-5-Diffs.
  2. `WiederholungErzeugungAppStartUITests` scheiterte innerhalb beider Volllauf-Versuche früh nach
     einem unaufgefordert protokollierten Orientierungswechsel direkt nach Simulator-Kaltstart,
     lief isoliert jedoch zweimal fehlerfrei durch – dieselbe Umgebungskorrelation wie oben, kein
     neuer Befund.

**B-3**: `docs/testing/README.md`s `AppStartUITests`-Zeile korrigiert: beschreibt jetzt den
tatsächlichen Label-Vergleichsmechanismus samt Lazy-List-Vorbehalt.

**N-1 bis N-7**: alle wie oben beschrieben behoben (Statuskopf/Paket-B-Abschnitt korrigiert,
Retry-Docstring-Überanspruch entfernt, Kommentar zum Suspension Point korrigiert,
`AppStartUITests.swift`-Docstrings auf tatsächliche Beweiskraft zurückgeführt,
„Schließt den Container"-Formulierung korrigiert, veraltete `EinrichtungUITests.swift`-Referenz
entfernt/durch `AppStartUITests.swift` ersetzt, historische Anmerkungen in
`docs/01_produktspezifikation_und_entwicklungsplan.md` und `docs/architecture/projektstruktur.md`
ergänzt).

Vollständige Rohlog-Belege für alle oben genannten Nachweise: siehe
`docs/reviews/p9-1-schritt-5-nachtrag-logs/INDEX.md`.

## Ergebnis der Nachprüfung

Gezielte Nachprüfung durch einen neu gestarteten, unabhängigen Opus-Reviewer (die ursprüngliche
Review-Sitzung war technisch nicht fortsetzbar; der Reviewer erhielt diesen persistierten
Erstbericht, den vollständigen Diff und alle Rohlogs als Kontext, gemäß `CLAUDE.md` §8). Prüfte
ausschließlich B-1/B-2/B-3/N-1 bis N-7 sowie dadurch verursachte Regressionen.

**Alle zehn Befunde (B-1, B-2, B-3, N-1 bis N-7) sachlich bestätigt behoben, keine Regression durch
die Nachbesserung selbst.**
Der Reviewer prüfte nicht nur „Datei geändert", sondern rechnete die B-2-Beweisführung eigenständig
nach (Auszählung aller 15 UI-Testklassen gegen alle Logs) und führte selbst
`swift test --filter "UpdateFaehigkeitTests|ErsteinrichtungAbschlussPersistenzTests|StammdatenEinrichtungTests"`
aus (**17/17 grün**) als zusätzlichen Nachweis für die zuletzt geänderten Testdateien.

Dabei fand er drei verpflichtende, aber nicht blockierende Korrekturen an dieser Dokumentation
selbst (unten als D-1 bis D-3 umgesetzt) sowie vier Folgearbeitspunkte. Keiner davon erfüllt ein
Blockerkriterium aus §8 (kein Datenverlust, kein Sicherheitsrisiko, kein Architektur- oder
Scope-Bruch, keine unerfüllte explizite Anforderung).

### Umgesetzte Dokumentationskorrekturen (D-1 bis D-3)

- **D-1** (`p9-1-schritt-5-nachtrag-logs/INDEX.md`): Die Behauptung, die UI-Test-Abdeckung sei
  „durch die vier Batch-Läufe lückenlos erbracht", war unrichtig zugeordnet – vier Klassen
  (`AusgabenListeFilterUITests`, `AusgabenListeUITests`, `AusgabenUITests`,
  `AusgabenUITestsLaunchTests`, 21 Tests) sind ausschließlich durch ihren grünen Teil des
  Volllaufs abgedeckt, nicht durch einen Batch. Richtiggestellt: Abdeckung vollständig, aber aus
  zwei Quellen. Zusätzlich wurde die Ursachenanalyse der Volllauf-Fehlschläge durch den vom
  Reviewer tatsächlich belegten Mechanismus ersetzt: 68 Landscape-Orientierungswechsel in beiden
  Volllauf-Logs, 0 in jedem Batch-/Isoliert-Log; alle Tests vor dem ersten Wechsel grün; ein im
  Querformat unvollständig materialisierter Kategoriebaum als Fehlerbild; Nachweis, dass derselbe
  Mechanismus auch eine von „Bar“ unabhängige Zeile (`Sonstiges`) betrifft und damit
  schritt-5-unabhängig ist. Die verbleibende Beweisgrenze (kein direkter Volllauf-Vergleich gegen
  `41be0c6`) ist jetzt explizit benannt statt implizit verschwiegen.
- **D-2** (`p9-1-schritt-5-nachtrag-logs/INDEX.md`): Die Behauptung, seit dem letzten vollständigen
  `scripts/pruefen.sh`-Lauf seien „ausschließlich `AusgabenUITests/*.swift`-Dateien" geändert
  worden, war falsch – `Ausgaben/AusgabenApp.swift` (Produktivcode) und zwei Testdateien wurden
  danach noch geändert. Richtiggestellt, inklusive des 17/17-Nachweises des Reviewers; siehe unten
  für den daraufhin durchgeführten erneuten `scripts/pruefen.sh`-Lauf.
- **D-3** (dieses Dokument): Die Aufzählung der Lazy-List-Scroll-Fixes unter „Vorgenommene
  Nachbesserungen“ war unvollständig (fehlten `VerwaltungUITests.swift`,
  `StandardZahlungsquelleUITests.swift`, `SicherungImportUITests.swift`) – ergänzt. Zusätzlich
  wurde oben ein Hinweis zur zweigeteilten Review-Historie von Paket B ergänzt.

### Dokumentierte Folgearbeit (F-1 bis F-4, nicht Teil dieser Paketphase)

- **F-1**: Vier `verwaltung.zahlungsquelle.neu.schaltflaeche`-Taps (in `ErfassungDetailUITests.swift`,
  `StandardZahlungsquelleUITests.swift`, `SicherungImportUITests.swift`, `VerwaltungUITests.swift`)
  bleiben ohne Scroll-Ausweich; im Hochformat unauffällig, im (durch den oben beschriebenen
  Volllauf-Mechanismus ausgelösten) Querformat potenziell fragil.
- **F-2**: `scrolleBisSichtbar` liegt inzwischen siebenfach dupliziert in verschiedenen UI-Test-Dateien
  vor, in zwei Signaturvarianten – Kandidat für einen gemeinsamen Helfer in
  `UITestUnterstuetzung.swift`.
- **F-3**: `UpdateFaehigkeitTests.swift`s einleitender Kommentar spricht weiterhin summarisch von
  „wird geschlossen“, obwohl die präzise ARC-Erklärung erst weiter unten steht – sprachlich, nicht
  fachlich, ungenau.
- **F-4**: `Bestandsabbild` in `UpdateFaehigkeitTests.swift` dupliziert das bestehende
  Wertabbild-Muster aus `MigrationTests.swift` (dort `private`) – möglicher Kandidat für eine
  gemeinsame Testhilfe.

Zusätzlich hält der Reviewer als **verbleibendes Risiko nach APPROVED** fest (keine dieser Punkte
ist ein Schritt-5-Blocker, alle bereits an anderer Stelle geplant oder bewusst zurückgestellt): I-15
ist nur simulator-/persistenzseitig belegt, nicht auf dem Gerät (G-9 steht aus, Stopp B);
`initialisierungLaeuft` ist konstruktiv, aber ungetestet; die UI-Test-Suite bleibt gegenüber
Viewport-Verkleinerung fragil; `RegelnUITests.testVergangeneTermineNacherzeugenErstelltTatsaechlichAusgabenInDerVergangenheit`
ist ein bekannter, vorbestehender, kalenderdatumsabhängiger Fehlschlag außerhalb des Scopes, der als
Folgearbeit eingeplant werden sollte statt dauerhaft unbeachtet zu bleiben; die Batch-Beweisführung
kann Wechselwirkungen zwischen Testklassen grundsätzlich nicht ausschließen (als für die geänderten,
mit `UI_TESTS_IN_MEMORY_SPEICHER=1` isolierten Klassen vertretbar eingestuft).

## Finales Urteil

**APPROVED.** Alle Anforderungen aus dem Prüffokus sind erfüllt und durch Tests bzw. Codeprüfung
belegt. Die drei Dokumentationskorrekturen (D-1 bis D-3) sind vor diesem Abschluss umgesetzt. Die
vier Folgearbeitspunkte (F-1 bis F-4) sowie die unter „verbleibendes Risiko“ genannten Punkte werden
nicht in dieser Paketphase behoben, da keiner ein Blockerkriterium nach `CLAUDE.md` §8 erfüllt;
`RegelnUITests.testVergangeneTermineNacherzeugenErstelltTatsaechlichAusgabenInDerVergangenheit` und
F-1/F-2 werden als konkrete Folgearbeit für einen späteren Schritt vermerkt.
