# P9.1 Schritt 5 – Kurzplan: Ersteinrichtung entfällt (v2, nach Gegenprüfung)

Geprüfter Stand: `674c50a` (Schritt 4, `APPROVED`), Arbeitsbaum bei Planerstellung sauber. Bezug:
`docs/reviews/p9-1-akzeptanzmatrix.md` E-10, E-11, E-18, E-19, I-11, I-15, Abschnitt 12 Zeile „5“.

**Status (aktualisiert nach Umsetzung):** Paket A ist committet als `41be0c6`, gegengeprüft
**APPROVED** (die Gegenprüfung hat die 14 Tests der beiden betroffenen Suiten selbst erfolgreich
ausgeführt). **Paket B ist implementiert**, zweimal gegengeprüft und nachgebessert
(`REVISION_REQUIRED` → Startreihenfolge/Wiedereintrittssperre; `REVISION_REQUIRED` →
UI-Test-Präzision/Fixture-Vollständigkeit/Baseline-Nachweis), Ergebnis der integrierten
Schritt-5-Risikoprüfung siehe `docs/reviews/p9-1-schritt-5-review.md`. Der Rest dieses Dokuments
beschreibt den Planungsstand vor der Umsetzung und wird nicht rückwirkend an jede Nachbesserung
angepasst.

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

**Historischer Planungsstand vor der Freigabe.** Die hier gelöste Start-/Retry-Frage war die
Voraussetzung für die spätere Freigabe und Umsetzung von Paket B – **inzwischen erteilt und
umgesetzt**, siehe Statuszeile am Kopf dieses Dokuments und `docs/reviews/p9-1-schritt-5-review.md`.

**Dateien:** `Ausgaben/AusgabenApp.swift`; löschen `Ausgaben/Einrichtung/EinrichtungAnsicht.swift`,
`AusgabenUITests/EinrichtungUITests.swift`; `AusgabenUITests/UITestUnterstuetzung.swift`;
`AusgabenUITests/StandardZahlungsquelleUITests.swift` (zwei Tests, Befund 2);
`AusgabenUITests/SicherungImportUITests.swift` (Fixture, Befund 1); neue
`Tests/AusgabenPersistenzTests/UpdateFaehigkeitTests.swift` (T-45, T-46 – T-44 existiert bereits seit
Schritt 3); Doku `docs/01_…`, `docs/02_…`, `docs/architecture/systemuebersicht.md`,
`docs/architecture/projektstruktur.md`.

#### Zwei-Phasen-Aufbau von `initialisieren()` (löst die offene Frage)

**Phase 1 – ausschließlich fehlschlagfähige Vorbereitung; nichts wird veröffentlicht, kein
Hintergrundlauf startet:**

1. `container`/`speicher` erzeugen (unverändert).
2. `try await StammdatenEinrichtung(abschluss: speicher).abschliessen(zahlungsquellen: [.init(name: "Bar", istStandard: true)], heute: uhr.heute())`.
3. `if verwendetTestSpeicher { try await seedeWiederholungsTestserieFallsAngefordert(...) }`.
   **Automatische Einrichtung liegt vor dem Wiederholungs-Testseed.** Der interne Aufruf
   `StammdatenEinrichtung(...).abschliessen(zahlungsquellen: [], heute:)` in dieser Funktion wird
   dadurch zu einem garantierten No-op – bleibt unverändert im Code stehen (kleinstmögliche Diff),
   aber mit einem Kommentar, der das ausdrücklich als No-op dokumentiert.
4. `sicherungsVerzeichnis` ermitteln, `sicherungsVerwaltung = try DateibasierteSicherungsVerwaltung(verzeichnis:)`.
5. `wiederholungsErzeugungsLauf`, `wiederholungsRegelverwaltung`, `ausloeser`, `neueRepositories`
   lokal bauen – reine, nicht werfende Initialisierer; noch keine Zustandszuweisung, kein `Task`.
6. **Entfällt gegenüber heute:** `let bestand = try await neueRepositories.kategorien.alle(...)`.
   Diente bisher ausschließlich der Ermittlung von `erfordertEinrichtung`, das mit Paket B komplett
   wegfällt (die Bar-Einrichtung in Schritt 2 macht einen leeren Bestand strukturell unmöglich) –
   Streichung reduziert die fehlschlagfähige Fläche zusätzlich, statt sie nur umzusortieren.

**Phase 2 – ausschließlich Veröffentlichung und Hintergrundstarts; nicht mehr fehlschlagfähig, läuft
nur, wenn Phase 1 vollständig durchgelaufen ist:**

7. `wiederholungsAusloeser = ausloeser`.
8. `repositories = neueRepositories` – einzige Stelle, die `WurzelAnsicht` sichtbar macht, kein
   `erfordertEinrichtung`-Zweig mehr.
9. `Task { await ausloeser.beiStart() }`.
10. `Task { try? await PapierkorbBereinigung().bereinigen(...) }`.

Jeder Fehler in Phase 1 springt in den bestehenden `catch`-Block, **bevor** Phase 2 beginnt: kein
`wiederholungsAusloeser`, kein `repositories`, kein Hintergrund-`Task`. Ein fehlgeschlagener Versuch
hinterlässt damit strukturell keine weiterlaufenden alten Auslöser – es gab nie welche, weil Phase 2
nicht teilweise ausgeführt werden kann (sie enthält selbst keine `throw`-fähige Operation mehr).

**Ausdrücklich nicht behauptet:** Die Atomarität von `abschliessen(...)` (Phase-1-Schritt 2) sichert
nur zu, dass Kategorien/Zahlungsquellen nie in einem Teilzustand landen. Sie sagt nichts über
Container-Öffnen, Sicherungsverzeichnis oder Repository-Aufbau (Phase-1-Schritte 1, 4, 5) aus – deren
Fehlschläge werden vom selben äußeren `catch` aufgefangen, unabhängig von Schritt 2. Alle
Fehlerursachen führen zum selben `ContentUnavailableView` mit „Erneut versuchen“.

#### Wiedereintritts-Sperre gegen parallele Retry-Versuche

`guard repositories == nil else { return }` allein reicht nicht: `initialisieren()` enthält vor der
ersten `await`-Stelle bereits mehrere synchrone `try`-Schritte (u. a. Container öffnen). Der
MainActor kooperiert nur an `await`-Grenzen, nicht dazwischen – zwei rasch aufeinanderfolgende Aufrufe
(z. B. ein Doppeltipp auf „Erneut versuchen“) können die Guard beide passieren, bevor der erste seinen
ersten Suspension Point erreicht. Ohne weitere Sperre könnten zwei vollständige Phase-1-Durchläufe
parallel laufen und am Ende zwei `beiStart()`- sowie zwei `PapierkorbBereinigung()`-Hintergrundläufe
auslösen. Die bereits `APPROVED`-geprüfte Paket-A-Zusicherung
(`testGleichzeitigeAufrufeVerhindernDoppeltenBestand`, TOCTOU-Schutz von
`ErsteinrichtungAbschluss.abschliessen(...)`) deckt nur die Kategorien-/Zahlungsquellen-Persistenz
selbst ab, nicht diese App-seitigen Hintergrundläufe.

**Fix – kein neuer allgemeiner Mechanismus, sondern derselbe Sperr-/Deaktivierungs-Ansatz wie an den
bestehenden Stellen `wirdGespeichert` (`EinrichtungAnsicht`, entfällt zwar mit Paket B, aber das
Muster bleibt) bzw. `laeuftSchreibvorgang` (`ZahlungsquelleDetailAnsicht`):** ein zusätzliches
`@State private var initialisierungLaeuft = false`, synchron als Teil der bestehenden Guard-Zeile
geprüft und gesetzt, bevor irgendein `try`/`await` beginnt, und in einem `defer` am Funktionsende
zurückgesetzt:

```swift
guard repositories == nil, !initialisierungLaeuft else { return }
initialisierungLaeuft = true
defer { initialisierungLaeuft = false }
```

Da diese drei Zeilen vollständig synchron vor der ersten `await`-Stelle laufen, sieht ein zweiter,
während des ersten Versuchs ausgelöster Aufruf `initialisierungLaeuft == true` und kehrt sofort
zurück – keine zwei parallelen Phase-1-Durchläufe, also auch keine zwei Hintergrundläufe.

**Fehlerzustand bei Retry, sichtbar gemacht:** Die Retry-Schaltfläche erhält `disabled(initialisierungLaeuft)`
plus ein `ProgressView`-Overlay während eines laufenden Versuchs – dasselbe Muster wie
`EinrichtungAnsicht.wirdGespeichert` heute. Ein zweiter Tipp ist damit UI-seitig gar nicht erst
möglich, nicht nur durch die Sperre im Hintergrund abgefangen. `initialisierungsFehler` wird am
Anfang von Phase 2 (nur bei Erfolg) explizit auf `nil` gesetzt, statt sich allein auf die
Vorrangregel `if let repositories` im `Group`-Branching zu verlassen – macht das Verhalten
unabhängig von dessen Reihenfolge, statt sich impliziten Nebeneffekten zu überlassen.

**Veröffentlichung der fertigen Repositories:** `repositories = neueRepositories` bleibt der einzige
Punkt, an dem `WurzelAnsicht` sichtbar wird, und läuft laut Phase 2 grundsätzlich erst, nachdem jede
fehlschlagfähige Vorbereitung (Bar-Einrichtung, Sicherungsverzeichnis, Repository-Aufbau) bereits
erfolgreich war – nie ein teilweise nutzbares `AppRepositories`.

#### Kleinster passender Nachweis: Fehler → Retry → erfolgreicher Start

**Ein einzelner neuer UI-Test**, direkt neben T-36 (kein neuer allgemeiner Testbaustein – ein
zusätzliches, minimales Test-Only-Launch-Flag nach demselben etablierten Muster wie
`UI_TESTS_IN_MEMORY_SPEICHER`/`UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE`/`UI_TESTS_IMPORT_DATEI_PFAD`):
z. B. `UI_TESTS_ERSTVERSUCH_EINRICHTUNG_SCHLAEGT_FEHL=1` lässt genau den ersten Aufruf von
`StammdatenEinrichtung.abschliessen(...)` in Phase 1 einmalig einen festen Testfehler werfen (Zähler,
kein wiederkehrender Fehler). Der Test:
1. startet die App frisch mit diesem Flag,
2. erwartet den Fehlerzustand mit „Erneut versuchen“,
3. tippt genau einmal auf „Erneut versuchen“,
4. erwartet den erfolgreichen Start (Tab-Leiste direkt, kein Einrichtungsbildschirm) und dass „Bar“
   in der Verwaltungsliste **genau einmal** und als Standard erscheint.

**Korrigiert nach Umsetzung (Opus-Nachprüfung, siehe `docs/reviews/p9-1-schritt-5-review.md`):** Der
Test ist **kein** Nachweis gegen einen doppelten Durchlauf oder für die Wiedereintritts-Sperre.
`AusgabenModelContainer.erzeugeInMemory()` liefert je Aufruf einen frischen, leeren Container – der
Retry beginnt strukturell mit leerem Bestand, eine Dublette aus dem ersten Versuch wäre über diesen
Test gar nicht beobachtbar. Er belegt ausschließlich den sichtbaren Fehler-/Retry-Ablauf (Fehlerzustand
→ ein Tap → sichtbar erfolgreicher Start mit korrekt markiertem „Bar"). Die Atomaritäts-/
Wiederholungszusicherung selbst (kein Teilbestand, keine doppelte „Bar“-Zeile) ist durch die
`APPROVED`-geprüften Paket-A-Persistenztests
(`testInjizierterFehlerBeiMarkierterBarEingabeHinterlaesstKeinenTeilbestand`,
`testNeustartNachFehlgeschlagenemAbschlussZeigtEinrichtungErneut`) abgedeckt; die Wiedereintritts-Sperre
selbst bleibt ausschließlich durch Codeprüfung abgesichert, nicht durch einen Test.

**Pflicht-Tests (zusätzlich zu Befund 1/2, dem Retry-Nachweis oben und den bereits in Paket A
gedeckten):**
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
**integrierte** Start-/Persistenzrisiko aus Paket A+B zusammen (Zwei-Phasen-Aufbau von
`initialisieren()`, Wiedereintritts-Sperre `initialisierungLaeuft`, Backfill-Freiheit I-11, die beiden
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
Dokuments: Paket A ist committet (`41be0c6`, `APPROVED`), Paket B ist implementiert, zweimal
nachgebessert und Gegenstand der integrierten Risikoprüfung in
`docs/reviews/p9-1-schritt-5-review.md`.
