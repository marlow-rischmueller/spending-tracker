# P9.1 Schritt 5 – Kurzplan: Ersteinrichtung entfällt (v2, nach Gegenprüfung)

Geprüfter Stand: `674c50a` (Schritt 4, `APPROVED`), Arbeitsbaum bei Planerstellung sauber. Bezug:
`docs/reviews/p9-1-akzeptanzmatrix.md` E-10, E-11, E-18, E-19, I-11, I-15, Abschnitt 12 Zeile „5“.

**Status:** Paket A ist implementiert und gegengeprüft **APPROVED** (die Gegenprüfung hat die 14 Tests
der beiden betroffenen Suiten selbst erfolgreich ausgeführt; Details in dessen Abschnitt) und wird als
`P9.1 Schritt 5A: Standardmarkierung bei der Einrichtung vorbereiten` committet. **Paket B ist nicht
freigegeben** – weder implementiert noch zur Implementierung freigegeben, unabhängig vom Ausgang der
Paket-A-Prüfung.

**v1 war `REVISION_REQUIRED`** (drei Befunde). Diese Fassung behebt sie konkret:

## Befund 1 (B-6) – Sortierungskollision in der Importfixture

Mit automatisch angelegtem „Bar“ (sortierung 0) verschieben sich die im B-6-Test lokal angelegten
Quellen: „Lokal-Standard“ erhält sortierung 1, „Lokal-Zweite“ sortierung 2. Die Importfixture
`Testdateien.schreibeMarkierteNeueZahlungsquelleDatei(an:)` (`AusgabenUITests/SicherungImportUITests.swift`)
schreibt „Datei-Standard“ fest mit `sortierung: 1` – identisch mit „Lokal-Standard“. Regel 4 entscheidet
bei Gleichstand über die zur Testlaufzeit zufällig vergebene lokale UUID statt über die sortierung; der
Test würde nicht mehr deterministisch beweisen, was er behauptet.

**Fix:** `sortierung` der Fixture-Zahlungsquelle von `1` auf `100` anheben, mit Kommentar: bewusst
deutlich oberhalb jeder im Test lokal erzeugten Quelle (inkl. „Bar“ mit sortierung 0), damit Regel 4
die lokale Quelle „Lokal-Standard“ eindeutig über die sortierung gewinnt, nicht über den
UUID-Tiebreak. Bestehende Namens-/Rollen- und Abbruchassertions (`verworfenZeile`, `danachZeile`,
alle übrigen Erwartungen) bleiben unverändert – nur die Fixture-Zahl und ihr Kommentar ändern sich.
Gehört zu Paket B (dieselbe Datei wie der App-Start-Umbau).

## Befund 2 – „Bar ist Standard“ ersetzt keine der beiden Ausgangslagen

Die ursprünglichen Fälle „genau eine aktive Quelle ohne Markierung“
(`testEinzigeZahlungsquelleIstAlsStandardGekennzeichnet`) und „mehrere aktive Quellen ohne
Markierung“ (`testStandardquelleKannAusgewaehltUndGewechseltWerden`) bleiben bestehen – nicht durch
eine „Bar ist bereits Standard“-Variante ersetzt.

**Geprüfter Weg, beide Zustände trotz automatischem „Bar“ herzustellen:** Archivieren mit
Nachfolgeentscheidung reicht nicht – `ZahlungsquelleDetailAnsicht.archivierenMitUebergabe(an:)` ruft
immer `archivierenMitStandardwechsel(id:neuerStandard:heute:)` auf; sowohl im „genau eine verbleibt“-
als auch im „mehrere verbleiben“-Fall wird dabei eine konkrete Nachfolgerin **explizit markiert**
(`StandardquelleUebergabeAnsicht`, Zeile 281: `onBestaetigen(verbleibende.count >= 2 ? auswahl :
verbleibende.first?.metadaten.id)`). Nur der dritte, bislang ungetestete Fall – **keine** Quelle
verbleibt (`verbleibende.first == nil` → `onBestaetigen(nil)`) – ruft
`archivierenMitStandardwechsel(id: bar.id, neuerStandard: nil, ...)` auf und hinterlässt **keine**
Markierung irgendwo.

**Konkreter minimaler Weg (kein neuer allgemeiner Testbaustein, nur ein privater Hilfsschritt lokal
in `StandardZahlungsquelleUITests.swift`):** „Bar“ ist beim Start die einzige aktive Quelle. Vor der
eigentlichen Testhandlung: `Bar` öffnen → `zahlungsquelle.archivieren.schaltflaeche` tappen → da
`verbleibende == []`, zeigt `zahlungsquelle.uebergabe` den „keine“-Hinweis
(`zahlungsquelle.uebergabe.keine.hinweis`) → `zahlungsquelle.uebergabe.bestaetigen.schaltflaeche`
ist ohne Auswahl aktiv (`kannBestaetigen` bei `verbleibende.count < 2` immer wahr) und wird getappt.
Danach existiert keine aktive, keine markierte Quelle. Erst jetzt `legeZahlungsquellenAn(...)` wie
bisher aufrufen:

- `testEinzigeZahlungsquelleIstAlsStandardGekennzeichnet`: nach Archivieren „Bargeld“ neu anlegen →
  genau eine aktive Quelle, keine Markierung (Anlegen setzt nie `istStandard`) → unveränderte
  Zusicherungen (Ableitungsregel 2).
- `testStandardquelleKannAusgewaehltUndGewechseltWerden`: nach Archivieren „Bargeld“ und
  „Kreditkarte“ neu anlegen → zwei aktive Quellen, keine Markierung → unveränderte Zusicherungen
  (keine „Standard“-Kennzeichnung, dann explizite Wahl/Wechsel wie bisher).

`testArchivierenDerStandardquelleVerlangtEineNachfolgeentscheidung` und
`testNeueErfassungWirdMitDerStandardquelleVorbelegt` legen ihre Standardquelle über
`zahlungsquelle.standard.festlegen.schaltflaeche` explizit fest, bevor sie geprüft wird – das
überschreibt „Bar“ ohnehin unabhängig von dessen Ausgangszustand. Keine Codeänderung, nur
Gegenlesen mit einer zusätzlich aktiven „Bar“-Zeile im Bestand.

**Zahl konsistent:** Genau **zwei** Tests in `StandardZahlungsquelleUITests.swift` erhalten eine neue
Vorbereitung (Bar archivieren). Der B-6-Test in `SicherungImportUITests.swift` ist ein **dritter,
unabhängiger** Fix (Sortierungswert, Befund 1) – keine Überschneidung, keine Neuzählung nötig.

## Befund 3 – Zwei prüfbare Pakete mit fester Startreihenfolge

### Paket A – Domain/Persistenz: explizite Standardmarkierung, App-Start unverändert

**Dateien:** `Sources/AusgabenDomain/Einrichtung/StammdatenEinrichtung.swift` (`ZahlungsquelleEingabe`
erhält `istStandard: Bool = false`), `Tests/AusgabenDomainTests/Repositories/StammdatenEinrichtungTests.swift`,
`Tests/AusgabenPersistenzTests/ErsteinrichtungAbschlussPersistenzTests.swift`. **Keine** Änderung an
`AusgabenApp.swift`, `EinrichtungAnsicht.swift` oder UI-Tests.

**Pflicht-Tests (neu, zusätzlich zu den bestehenden Fällen):**
- Domain: `abschliessen(zahlungsquellen: [.init(name: "Bar", istStandard: true)], ...)` legt „Bar“
  mit `istStandard == true` an; Reihenfolge/`sortierung` unverändert geprüft wie bisher.
- Persistenz (T-19-Anteil): derselbe Aufruf gegen `SwiftDataSpeicher` – genau ein `save()`, „Bar“
  trägt `istStandard == true` nach dem Schreiben (bereits durch die bestehende Normalisierung in
  `ErsteinrichtungAbschluss+SwiftDataSpeicher.swift` abgedeckt – nur der Fall mit `istStandard: true`
  fehlt bisher als Testfall).
- Persistenz (T-19-Anteil, Fehler-Wiederholung): injizierter Fehlschlag vor `sichernMitRollback()`,
  danach erneuter Aufruf mit denselben Eingaben – kein Teilzustand, kein doppeltes „Bar“ (Muster wie
  `testInjizierterFehlerHinterlaesstKeinenTeilbestand`/`testWiederholungNachFehlerBleibtKorrekt`, nur
  mit „Bar“-Eingabe statt „Girokonto“).
- Persistenz (T-19-Anteil, Bestands-No-op): `abschliessen(...)` gegen einen bereits nicht-leeren
  Kategorienbestand mit `istStandard: true`-Eingabe ist ein No-op – keine „Bar“-Zeile, keine
  Markierungsänderung. Das ist die Vertragsebene der Bar-spezifischen No-op-Zusicherung; die
  vollständige app-startseitige T-25 (siehe unten) ist Sache von Paket B.

**Status: implementiert, uncommittet.** `ZahlungsquelleEingabe` erweitert, drei neue Fälle in
`ErsteinrichtungAbschlussPersistenzTests.swift` (Nachweise 2–4), ein neuer Fall in
`StammdatenEinrichtungTests.swift` (Nachweis 1). Zusätzlich musste `SpeicherFake.abschliessen(...)`
(`Tests/AusgabenDomainTests/Repositories/Testhilfen/SpeicherFake.swift`, Testinfrastruktur, keine
Persistenzimplementierung) korrigiert werden: Es leitete neue Zahlungsquellen bisher über
`speichern(_:heute:)` an, das `istStandard` bei einer Neuanlage laut E-10-Vertrag immer verwirft –
der neue Domain-Test schlug dadurch zunächst real fehl. Fix: Direkteinfügung wie in der echten
`ErsteinrichtungAbschluss+SwiftDataSpeicher`-Umsetzung, die `istStandard` bei `abschliessen(...)`
unverändert aus der übergebenen Fassung übernimmt. Ergebnisse:
- `xcrun swift-format lint --strict --recursive Sources Tests` – keine Befunde.
- `swift build -Xswiftc -warnings-as-errors` – Build complete, keine Warnungen.
- `swift test -Xswiftc -warnings-as-errors --no-parallel --filter "StammdatenEinrichtungTests|ErsteinrichtungAbschlussPersistenzTests"` –
  **14/14 Tests grün** (6 Domain, 8 Persistenz), exit 0.

**Stopp nach Paket A:** Selbstprüfung durch den Hauptagenten (Tests, Diff), **kein** Opus-Review –
reines Domain-/Persistenz-Vertragspaket ohne Berührung des App-Startpfads, kein eigenständiges
Start-/Persistenzrisiko. **Ergebnis: gegengeprüft `APPROVED`** – die Gegenprüfung hat die 14 Tests
beider Suiten (`StammdatenEinrichtungTests`, `ErsteinrichtungAbschluss – Persistenz`) selbst
erfolgreich ausgeführt. Committet als `P9.1 Schritt 5A: Standardmarkierung bei der Einrichtung
vorbereiten` (die vier Code-/Testdateien plus dieser Plan).

### Paket B – App-Start: automatische Einrichtung, Wegfall der Ansicht, Starthelfer/Tests

**Noch nicht freigegeben.** Vor Beginn muss zusätzlich zur unten stehenden Startreihenfolge geklärt
werden, wie die Veröffentlichung von `repositories` und der Start der Hintergrundauslöser
(`ausloeser.beiStart()`, `PapierkorbBereinigung`) sich zu einem **später** – nach einem zunächst
erfolgreichen Durchlauf – auftretenden Initialisierungsfehler und einem anschließenden Retry
verhalten: Ein Retry ruft `initialisieren()` laut `guard repositories == nil` nur erneut vollständig
auf, wenn `repositories` tatsächlich `nil` geblieben ist. Offen ist, ob es einen Zwischenzustand geben
kann, in dem Hintergrundauslöser bereits liefen, `repositories` aber (durch einen späteren Fehler in
Schritt 6/7 der Reihenfolge unten) doch nicht gesetzt wird, und was ein Retry dann mit den bereits
gestarteten Auslösern macht (erneuter, zweiter `beiStart()`-Lauf auf einer neuen `WiederholungsErzeugungsLauf`-
Instanz aus einem verworfenen Versuch). Diese Klärung ist Voraussetzung für die Freigabe von Paket B,
nicht Teil der unten dokumentierten, bereits feststehenden Reihenfolge für den regulären Erfolgsfall.

**Dateien:** `Ausgaben/AusgabenApp.swift`; löschen `Ausgaben/Einrichtung/EinrichtungAnsicht.swift`,
`AusgabenUITests/EinrichtungUITests.swift`; `AusgabenUITests/UITestUnterstuetzung.swift`;
`AusgabenUITests/StandardZahlungsquelleUITests.swift` (zwei Tests, Befund 2);
`AusgabenUITests/SicherungImportUITests.swift` (Fixture, Befund 1); neue
`Tests/AusgabenPersistenzTests/UpdateFaehigkeitTests.swift` (T-45, T-46 – T-44 existiert bereits seit
Schritt 3); Doku `docs/01_…`, `docs/02_…`, `docs/architecture/systemuebersicht.md`,
`docs/architecture/projektstruktur.md`.

**Festgelegte Startreihenfolge in `initialisieren()`** (ersetzt die bisherige Reihenfolge):

1. `container`/`speicher` erzeugen (unverändert).
2. **Sofort danach, awaited, vor allem Weiteren:**
   `try await StammdatenEinrichtung(abschluss: speicher).abschliessen(zahlungsquellen: [.init(name: "Bar", istStandard: true)], heute: uhr.heute())`.
   Schlägt dieser Aufruf fehl, springt der bestehende `catch`-Block direkt ein – `wiederholungsAusloeser`
   ist noch nicht gesetzt, kein Hintergrund-Task ist gestartet, `repositories` bleibt `nil`. Ein
   folgender Tap auf „Erneut versuchen“ ruft `initialisieren()` vollständig neu auf (bestehendes
   Muster, `guard repositories == nil`) und beginnt wieder bei Schritt 1 – nicht nur bei diesem Aufruf.
3. Wiederholungs-Objekte aufbauen (`wiederholungsErzeugungsLauf`, `wiederholungsRegelverwaltung`,
   `ausloeser`), `wiederholungsAusloeser = ausloeser` (unverändert, jetzt aber erst nach Schritt 2).
4. `if verwendetTestSpeicher { try await seedeWiederholungsTestserieFallsAngefordert(...) }` –
   **automatische Einrichtung liegt vor dem Wiederholungs-Testseed.** Kategorien und „Bar“ existieren
   bereits garantiert; der interne Aufruf
   `StammdatenEinrichtung(...).abschliessen(zahlungsquellen: [], heute:)` in dieser Funktion wird
   dadurch selbst zu einem garantierten No-op – bleibt unverändert im Code stehen (kleinstmögliche
   Diff), aber mit einem Kommentar, der das ausdrücklich als No-op dokumentiert statt stillschweigend
   redundant wirken zu lassen.
5. `Task { await ausloeser.beiStart() }` – **erst jetzt**, nachdem Kategorien/„Bar“/ggf. Testserie
   sicher stehen; der bislang bereits bestehende Grundsatz „App-Start-Auslöser blockiert nichts“
   bleibt unverändert (weiterhin `Task { }`, kein `await` auf dessen Abschluss).
6. `sicherungsVerzeichnis`/`sicherungsVerwaltung`/`neueRepositories` aufbauen (unverändert).
7. `repositories = neueRepositories` – **erst hier werden Repositories für die UI veröffentlicht**;
   `WurzelAnsicht` erscheint direkt, kein `erfordertEinrichtung`-Zweig mehr.
8. `Task { try? await PapierkorbBereinigung().bereinigen(...) }` – unverändert danach.

**Ausdrücklich nicht behauptet:** Die Atomarität von `abschliessen(...)` (Schritt 2) sichert nur zu,
dass Kategorien/Zahlungsquellen nie in einem Teilzustand landen. Sie sagt nichts über Container-Öffnen,
Sicherungsverzeichnis oder Repository-Aufbau (Schritte 1, 6) aus – deren Fehlschläge werden weiterhin
vom selben äußeren `catch` aufgefangen wie heute, unabhängig von Schritt 2. Beide Fehlerursachen
führen zum selben `ContentUnavailableView` mit „Erneut versuchen“, nicht zu unterschiedlichem
Verhalten.

**Pflicht-Tests (zusätzlich zu Befund 1/2 und den bereits in Paket A gedeckten):**
- **T-25 (app-startnah):** Persistenztest, der einen `SwiftDataSpeicher` mit bereits vorhandenem
  Kategorien- **und** Zahlungsquellenbestand öffnet und denselben Aufruf wie Schritt 2 oben ausführt –
  kein „Bar“, keine Duplizierung, keine veränderte Stammdatenzeile. Das ist die App-Start-Ebene der
  Bar-spezifischen No-op-Zusicherung aus Paket A.
- **T-36 (neu, UI, ersetzt `EinrichtungUITests`):** frischer Start ohne Einrichtungsbildschirm,
  Tab-Leiste direkt sichtbar, Standardkategorien und „Bar“ existieren, „Bar“ trägt „Standard“ in der
  Verwaltungsliste.
- **T-45/T-46 (`UpdateFaehigkeitTests.swift`):** befüllter `SchemaV6`-Store (Standardquelle,
  Händler-Standardkategorien, Logo-Deskriptoren – keine echten Bilddateien, die sind erst Schritt 7)
  wird geschlossen/erneut geöffnet, alle zu diesem Zeitpunkt existierenden Startpfade laufen
  (Ersteinrichtung, Papierkorb-Bereinigung, Wiederholungslauf); drei Zyklen für T-46. Kein Vorgriff auf
  echte Logo-Dateien, Verwaisten-Bereinigung (Schritt 7) oder G-9.

**Stopp nach Paket B:** Kein pauschaler „Fix-Commit vor Erstprüfung". Nach Abschluss von Paket B
(Implementierung + Tests, uncommittet) folgt zuerst **eine** gezielte lesende Opus-Prüfung für das
**integrierte** Start-/Persistenzrisiko aus Paket A+B zusammen (Reihenfolge in `initialisieren()`,
Atomarität/Retry inkl. der oben genannten offenen Klärung, Backfill-Freiheit I-11, die beiden
angepassten `StandardZahlungsquelleUITests` und der B-6-Fix aus Befund 1/2, T-45/T-46-Abdeckung) –
**keine** separate Routine-Prüfung von Paket A allein. Erst danach werden etwaige Befunde in **einem**
gebündelten Nachbesserungs-Commit behoben und gezielt nachgeprüft; der Abschlusscommit für Schritt 5
folgt erst nach dieser Nachprüfung, nicht vor der Erstprüfung.

## Nicht-Scope (beide Pakete)

Kein Löschen der aktuellen iPhone-Installation (E-18, separater Schritt), keine Logo-/Backup-Änderung,
kein Gerätecheck (G-6/G-9), kein Vorziehen von Stopp B, kein Eingriff in `.claude/worktrees/`.

## Historischer Planungsstopp (Ersterstellung dieses Plans)

Zum Zeitpunkt der Ersterstellung dieses Plans galt: Nur der Plan wird abgelegt, keine
Implementierung, kein Testlauf, kein Commit. **Überholt** – siehe den Statussatz am Kopf dieses
Dokuments und „Stopp nach Paket A": Paket A ist inzwischen implementiert, gegengeprüft `APPROVED`
und committet. Paket B bleibt bis zu einer gesonderten Freigabe unimplementiert.
