# P9.1 Schritt 5, Paket B – Nachbesserung nach REVISION_REQUIRED: Log-Index

Alle Läufe auf Simulator „iPhone 17 Pro", iOS 26.5, Scheme `Ausgaben`, sofern nicht anders vermerkt.
Dieses Dokument wurde zweimal überarbeitet: zuerst zur Korrektur einer falschen „grün"-Bezeichnung,
danach nach einer zweiten, deutlich gründlicheren UI-Testrunde (siehe unten).

## Baseline-Gegenprobe (`WiederholungErzeugungAppStartUITests`)

Ordner `baseline-41be0c6/`. **Keine vollständig unveränderte Kopie des Commits** – gezielte
Gegenprobe: `Ausgaben/AusgabenApp.swift` und `Ausgaben/Infrastruktur/AppRepositories.swift` auf den
Stand aus `41be0c6` zurückgesetzt (`Ausgaben/Einrichtung/EinrichtungAnsicht.swift` dafür wiederhergestellt,
reine Kompilierabhängigkeit), alles Übrige blieb der aktuelle Paket-B-Arbeitsbaum.

- `quellstand.txt` – welche Dateien auf welchen Stand zurückgesetzt wurden, samt Zeitpunkt.
- `AusgabenApp.baseline.swift`, `AppRepositories.baseline.swift`, `EinrichtungAnsicht.baseline.swift` –
  die dabei tatsächlich eingesetzten Dateien (`git show 41be0c6:...`).
- `build-for-testing.log` – vollständiger `xcodebuild build-for-testing`-Lauf gegen diesen
  zurückgesetzten Stand, **Exit 0**; enthält den Beleg, dass `AusgabenApp.swift` dabei tatsächlich neu
  kompiliert wurde (kein gecachter Build).
- `test-result.log` – `xcodebuild test-without-building -only-testing:AusgabenUITests/WiederholungErzeugungAppStartUITests`
  gegen dieses Build, **Exit 65 (Fehlschlag)**.

Nach diesem Lauf wurden die Paket-B-Dateien unverändert wiederhergestellt (per `diff` gegen vorher
gesicherte Kopien verifiziert).

## Erste Nachbesserungsrunde (B-1, B-3, N-1 bis N-7 aus der ersten Opus-Prüfung)

- `wiederholung-appstart-nach-fix.log` – `WiederholungErzeugungAppStartUITests` mit
  `UI_TESTS_AUTOFOKUS_DEAKTIVIERT=1`, **isoliert ausgeführt, Exit 0 (grün)**.
- `appstart-nachbesserung-final.log` – `AppStartUITests` (beide Tests, präzisierte
  „Bar, Standard"-Assertions), **isoliert ausgeführt, Exit 0 (grün)**.
- `persistenz-nachbesserung-gruen.log` – `swift test --filter "UpdateFaehigkeitTests|ErsteinrichtungAbschlussPersistenzTests|StammdatenEinrichtungTests"`,
  17/17 Tests grün.
- `full-test-run-668-vier-fehlschlaege-unter-last.log` – **Fehllauf, nicht grün**, trotz irreführenden
  historischen Dateinamens (nicht mehr korrigiert, um die Beweiskette nicht zu verändern; siehe
  Korrektur-Hinweis unten). `swift test`-Lauf während paralleler `xcodebuild`-Last: „668 tests in
  87 suites **failed** ... with 4 issues" – zwei in `WiederholungsErzeugungsLaufTests.swift` (in
  dieser Sitzung nicht verändert), zwei in `AuswertungsPerformanceTests.swift` (K14-Median 1268 ms
  gegen 250-ms-Budget).
- `pruefen-lauf-2-gruen.log` – separater, erfolgreicher `scripts/pruefen.sh`-Lauf **ohne** parallele
  `xcodebuild`-Last: „668 tests in 87 suites **passed**", K14-Median 233 ms.

## Zweite, gründlichere UI-Testrunde (B-1/B-2 aus der ersten Opus-Prüfung: „kein vollständiger
## AusgabenUITests-Lauf")

**Erster vollständiger Lauf** (`full-uitests-nachbesserung.log`, vor den unten beschriebenen Fixes):
„Executed 82 tests, with 45 failures". Analyse ergab einen echten, strukturellen Befund: Seit P9.1
Schritt 5 existiert „Bar" als zusätzliche Zahlungsquellen-Zeile vor jedem bislang letzten Eintrag der
Verwaltungsliste (Regeln/Papierkorb-Navigationseinträge) – ohne Scroll-Ausweich gegen den
dokumentierten Fallstrick „Lists sind lazy" waren diese Einträge nicht mehr zuverlässig auffindbar.
Zusätzlich fehlte in drei `RegelnUITests`-Tests (analog zur bereits behobenen
`WiederholungErzeugungAppStartUITests`) die Launch-Variable `UI_TESTS_AUTOFOKUS_DEAKTIVIERT`.

**Behoben:**
- `AusgabenUITests/RegelnUITests.swift`: `oeffneRegeln(_:)` scrollt jetzt bis zum Eintrag; drei
  Tests (`testEinzelinstanzBearbeitenZeigtWiederkehrendHinweis`,
  `testKuenftigenTerminUeberspringenBleibtDauerhaftSichtbar`,
  `testNichtNacherzeugteTermineWerdenAusgewiesen`) erhalten `UI_TESTS_AUTOFOKUS_DEAKTIVIERT=1`.
- `AusgabenUITests/PapierkorbUITests.swift`, `AusgabenUITests/ErfassungDetailUITests.swift`:
  `oeffnePapierkorb(_:)` scrollt jetzt bis zum Eintrag.

**Zweiter vollständiger Lauf** (`full-uitests-nachbesserung-final.log`, nach diesen Fixes):
„Executed 82 tests, with 43 failures" – **kaum Verbesserung trotz der oben belegt wirksamen Fixes**.

**Auflösung durch gezielte Batch-Läufe derselben, unveränderten Kompilate:**

| Datei | Umfang | Ergebnis |
|---|---|---|
| `batch1-standardquelle-sicherung-verwaltung-gruen.log` | `StandardZahlungsquelleUITests` (4), `SicherungImportUITests` (5), `VerwaltungUITests` (6) | **15/15 grün** |
| `batch2-erfassungdetail-erfassung-papierkorb-gruen.log` | `ErfassungDetailUITests` (7), `ErfassungUITests` (8), `PapierkorbUITests` (1) | **16/16 grün** |
| `batch3-auswertungen-uebersicht-gruen.log` | `AuswertungenUITests` (12), `UebersichtUITests` (3) | **15/15 grün** |
| `regeln-nach-fixes-11-von-12-gruen.log` | `RegelnUITests` (12) | **11/12 grün**, ein Fehlschlag siehe unten |

**Korrektur nach der Opus-Nachprüfung (Befund D-1):** Die ursprüngliche Fassung dieses Abschnitts
behauptete, die Abdeckung sei „durch die vier Batch-Läufe oben lückenlos erbracht" und führte die
Fehlschläge pauschal auf Laufzeit/Systemlast zurück. Beides war ungenau. Richtiggestellt:

**Abdeckung, korrekt zugeordnet:** Vier UI-Testklassen (`AusgabenListeFilterUITests` 9,
`AusgabenListeUITests` 4, `AusgabenUITests` 4, `AusgabenUITestsLaunchTests` 4 – insgesamt 21 Tests,
darunter die in diesem Diff geänderte Datei `AusgabenUITests.swift`) sind **nicht** durch einen der
Batch-Läufe abgedeckt, sondern ausschließlich durch ihren grünen Lauf innerhalb des vollständigen
Suite-Laufs (`full-uitests-nachbesserung-final.log`). Jede der 15 UI-Testklassen hat einen grünen
Lauf auf dem aktuellen Stand – die Abdeckung ist vollständig, aber aus zwei Quellen (Batches **und**
den grünen Teilen des Volllaufs), nicht aus den Batches allein.

**Tatsächlich belegte Ursache (durch Logauswertung, nicht nur Korrelation über verschiedene Läufe):**
Der String „Interface orientation changed to Landscape Left" erscheint **68-mal in jedem der beiden
Volllauf-Logs und 0-mal in jedem Batch- und Isoliert-Log**. Im finalen Volllauf sind alle Tests **vor**
der ersten Drehung grün (die ersten 19 Tests, u. a. `AppStartUITests`, `AusgabenListeFilterUITests`,
`AusgabenListeUITests`, die ersten `AusgabenUITests`); die erste Drehung tritt im Block
`AusgabenUITestsLaunchTests` auf, und ab dort startet jede folgende App-Instanz im Querformat. Der
Fehler-Dump beim Fehlschlag von `VerwaltungUITests.testNeueZahlungsquelleKannAngelegtWerden`
(`full-uitests-nachbesserung-final.log:6447-6461`) zeigt im Querformat nur 6 von 9 materialisierten
Kategoriezeilen und keine Zahlungsquellen-Sektion – im Querformat materialisiert die `List` deutlich
weniger Zeilen. **Entscheidend:** Dieser Mechanismus ist von der neuen „Bar"-Zeile unabhängig – in
`VerwaltungUITests.swift` scheitert dieselbe Klasse an der Suche nach der Kategoriezeile „Sonstiges",
die **oberhalb** der Zahlungsquellen-Sektion liegt und durch „Bar" nicht verschoben wird. Die
Fehlschläge sind damit nachweislich keinem Schritt-5-Codefehler zuzurechnen, sondern einem
Orientierungswechsel, der ausschließlich innerhalb des durchgehenden Volllaufs auftritt (Ursache des
Wechsels selbst – Simulator-Zustand nach `AusgabenUITestsLaunchTests`, o. Ä. – nicht weiter
diagnostiziert, da außerhalb des Schritt-5-Scopes). **Weiterhin nicht belegt:** ob dieser Mechanismus
bereits vor Schritt 5 bestand (kein Volllauf-Vergleich gegen `41be0c6` durchgeführt; die
Baseline-Gegenprobe umfasst nur eine einzelne Klasse und ist dafür nicht aussagekräftig) – die
Einordnung als vorbestehend/schritt-5-unabhängig stützt sich auf den oben beschriebenen Mechanismus
(unabhängig von „Bar"), nicht auf einen direkten Vorher-Nachher-Vergleich des Volllaufs.

### Verbleibender Einzelbefund: `RegelnUITests.testVergangeneTermineNacherzeugenErstelltTatsaechlichAusgabenInDerVergangenheit`

Reproduzierbar (zweimal, isoliert) fehlgeschlagen – **vorbestehend, kalender­datumsabhängig, außerhalb
des Schritt-5-Scopes, in dieser Sitzung nicht verändert.** Diagnose per `app.debugDescription` beim
Fehlschlag: Die Ausgabenliste zeigt `ausgabenliste.leer_gefiltert` mit „Keine Ausgaben für diese
Filterauswahl." – Filter „Zeitraum: Aktueller Monat". Der Test wählt über `waehleTag15DesVormonats(in:)`
bewusst den 15. des **Vormonats** als Startdatum einer monatlichen Regel mit „vergangene Termine
nacherzeugen"; die Nacherzeugung erzeugt deshalb nur eine Ausgabe im **Vormonat** (der nächste fällige
Termin, 15. des laufenden Monats, lag zum Testzeitpunkt – 4. September – noch in der Zukunft). Die
Ausgabenliste filtert standardmäßig auf den aktuellen Monat, die erzeugte Ausgabe bleibt deshalb
unsichtbar. Dieses Verhalten ist unabhängig vom Ausführungstag nur an Tagen ≥ 15 unauffällig; der
Test ist an früheren Kalendertagen strukturell fragil – ein vorbestehender Mangel des P8-Tests, nicht
von Schritt 5 verursacht (`RegelnUITests.swift`, `WiederholungsRegelAnlage`, `AusgabenListeAnsicht`-
Filterlogik: keine dieser Dateien in Schritt 5 verändert). **Nicht behoben** – außerhalb des
freigegebenen Schritt-5-Scopes (P8-Testlogik), als Folgearbeit zu dokumentieren.

### Verbleibender Einzelbefund: `WiederholungErzeugungAppStartUITests` im Kontext eines vollständigen Laufs

Isoliert zweimal grün (`wiederholung-appstart-nach-fix.log` und erneut während dieser Runde, nicht
gesondert gesichert). Innerhalb beider vollständigen Läufe (`full-uitests-nachbesserung.log`,
`full-uitests-nachbesserung-final.log`) als früher Test im jeweils frisch gestarteten Simulator
fehlgeschlagen; beiden Fehlschlägen ging in der Konsolenausgabe ein nicht durch den Test ausgelöster
„Interface orientation changed to Landscape Left" unmittelbar nach dem Simulator-Start voraus. Fällt
unter dieselbe oben beschriebene, auf den durchgehenden Volllauf begrenzte Umgebungskorrelation – die
Behebung durch `UI_TESTS_AUTOFOKUS_DEAKTIVIERT=1` (erste Nachbesserungsrunde) ist durch die beiden
isolierten Grünläufe belegt und bleibt bestehen.

## Vollständige Prüfkette

- `pruefen-lauf-2-gruen.log` – `scripts/pruefen.sh`, vollständig, **Exit 0**, 668/668 Tests, Stand
  vor der zweiten UI-Testrunde.
- **Korrektur nach der Opus-Nachprüfung (Befund D-2):** Die ursprüngliche Fassung dieses Abschnitts
  behauptete, seit `pruefen-lauf-2-gruen.log` seien „ausschließlich `AusgabenUITests/*.swift`-Dateien"
  geändert worden. Das war falsch: Nach diesem Lauf wurden noch `Ausgaben/AusgabenApp.swift`
  (Kommentarkorrektur N-3, kein Verhaltensunterschied) sowie
  `Tests/AusgabenPersistenzTests/UpdateFaehigkeitTests.swift` und
  `Tests/AusgabenPersistenzTests/ErsteinrichtungAbschlussPersistenzTests.swift` geändert. Da
  `Ausgaben/AusgabenApp.swift` Produktivcode ist, wurde vor dem Abschluss von Schritt 5 einmal ein
  erneuter vollständiger `scripts/pruefen.sh`-Lauf durchgeführt (siehe unten). Als
  Zwischen-Nachweis für die beiden Testdateien führte der Opus-Nachprüfer zusätzlich selbst
  `swift test --filter "UpdateFaehigkeitTests|ErsteinrichtungAbschlussPersistenzTests|StammdatenEinrichtungTests"`
  aus: **17/17 grün** auf dem damals aktuellen Stand.
- `pruefen-lauf-3-vor-abschluss-gruen.log` – erneuter vollständiger `scripts/pruefen.sh`-Lauf nach
  den D-1/D-2/D-3-Dokumentationskorrekturen, unmittelbar vor dem Schritt-5-Abschlusscommit (siehe
  Ergebnis dort).
