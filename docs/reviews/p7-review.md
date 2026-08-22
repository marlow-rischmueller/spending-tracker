# Opus-Review: P7 – Wiederkehrende Fachlogik

Pflicht-Review nach `CLAUDE.md` §8 (wiederkehrende Erzeugung, Nebenläufigkeit/Laufsperre,
Datenintegrität über mehrere Serien hinweg – riskantes, schwer reversibles Paket). Vom Hauptagenten
dokumentiert; Opus selbst legt keine Dateien an und schreibt keinen Produktivcode.

## Auftrag und geprüfter Stand

**Auftrag:** Unabhängige, rein lesende Prüfung der vollständigen P7-Implementierung gegen
`docs/reviews/p7-akzeptanzmatrix.md` (Version 1.2) – mit fünf gezielten Schwerpunkten: (1)
`WiederholungsErzeugungsLauf`/`laufenderTask`-Semantik bei einem *späteren* `heute` während eines
laufenden Aufrufs, (2) tatsächliche Mehrserien-Atomarität (Invariante 13), (3) Fachlogik im Detail
(Epochen-Algorithmus, Versionswechsel, Monats-/Jahresende, Wochenanker, Pausen, Kündigung,
Ausnahmen, Nacherzeugungswahl, Revisionsvergabe), (4) Architekturgrenzen (persistenzfreie Domäne,
genau eine app-weite Laufsperreninstanz, CloudKit-taugliches Schema V5, atomare
`lokalerZaehler`-Fortschreibung), (5) Testqualität einschließlich Timing-Flakiness der
Reentranztests und des Status des noch nicht auf einem Simulator ausgeführten UI-Tests.

**Geprüfter Stand (Runde 1):** `git diff 20692d1..ecbcc41` – `20692d1` ist der Stand unmittelbar vor
der Implementierung (P6 abgeschlossen), `ecbcc41` („P7: Wiederkehrende Fachlogik") die vollständige
Erstimplementierung: Domäne (`Sources/AusgabenDomain/Wiederholung/`), Persistenz (`SchemaV5`,
Migration, SwiftData-Umsetzung), schmale App-Integration (`Ausgaben/Wiederholung/`, `AusgabenApp.swift`),
27 neue Testdateien über alle drei Ebenen, 483 Tests insgesamt grün laut `scripts/pruefen.sh`.

## Runde 1 — Erstprüfung

**Ergebnis: `REVISION_REQUIRED`**

Der Reviewer hat den Diff vollständig gelesen (nicht nur überflogen), zusätzlich `Wiederholungsintervall.swift`
(P1a-Kern) zur Beurteilung der Anker-/Epochenlogik, `SwiftDataSpeicher.swift` (Kern-Transaktionsmuster),
alle sieben neuen atomaren SwiftData-Schreibpfade einzeln, die vollständige `SchemaV5`-Attributliste
sowie alle 18 Domain-Dateien auf reine `Foundation`-Importe geprüft (`grep`-gestützt, kein SwiftData/SwiftUI
in `AusgabenDomain`). Kein eigener Build/Testlauf – auftragsgemäß rein lesend.

> **Anforderungen/Architektur:** In der Substanz sehr sauber. Der Epochen-Algorithmus setzt K3
> (reine Inhaltsänderung ohne Wirkung auf Fälligkeitsdaten) strukturell durch, nicht durch
> Aufrufer-Disziplin. Die Laufsperre (`WiederholungsErzeugungsLauf`) entspricht der in Version 1.2
> der Matrix korrigierten `laufenderTask`-Semantik zeichengenau. Invariante 13 (Mehrserien-Atomarität)
> ist in der **Implementierung** nachweislich erfüllt: `vollstaendigenLaufDurchfuehren` enthält keinen
> einzigen Suspendierungspunkt vor dem einen `sichernMitRollback()` nach der Schleife über alle
> Serien. Genau eine app-weite `WiederholungsErzeugungsLauf`-Instanz wird korrekt sowohl in den
> Auslöser als auch in `WiederholungsRegelverwaltung` injiziert. `SchemaV5` ist vollständig
> CloudKit-tauglich (Vorgabewerte, keine `@Relationship`, kein `.unique`). Kein `REPLAN_REQUIRED`:
> keine Annahme der Matrix hat sich als ungeeignet erwiesen.
>
> **Konkrete Befunde – blockierend:**
> - **B-1:** Der einzige Ebene-3-Pflicht-Test (`WiederholungErzeugungAppStartUITests.swift:39`) kann
>   nicht bestehen, unabhängig vom Sandbox-Problem dieser Sitzung: `app.element(mitText: "9,99 €")`
>   verwendet einen exakten Label-Vergleich gegen eine `AusgabenZeile`, die Kategorie/Betrag/Datum zu
>   **einem** kombinierten Accessibility-Label zusammenfasst (im Projekt bereits an anderer Stelle
>   dokumentiert – alle bestehenden Betrags-Asserts verwenden deshalb `element(dasEnthaelt:)`), und
>   zusätzlich ein normales ASCII-Leerzeichen vor „€" statt des von `Geldbetrag.formatiert()`
>   erzeugten geschützten Leerzeichens (U+00A0). Die Nicht-Ausführung des Tests hat diesen am Code
>   eindeutig nachweisbaren Fehler verdeckt.
> - **B-2:** Der Verdacht des Auftraggebers bestätigt sich: `WiederholungsErzeugungPersistenzTests`s
>   Fixture `dreiSerien(...)` lässt nur **eine** Serie (`mehrereTermine`) tatsächlich Zeilen
>   schreiben; die pausierte und die bereits vollständig erzeugte Serie tragen ohnehin 0 neue Zeilen
>   bei. Damit belegt weder `testMehrSerienLaufInEinemSave` noch
>   `testInjizierterFehlerHinterlaesstKeineSerieTeilbestand` echte Mehrserien-Atomarität – beide
>   könnten eine (in Matrix-Version 1.0 verworfene) Pro-Serie-`sichernMitRollback()`-Variante nicht
>   von der korrekten Umsetzung unterscheiden. Reine Testlücke bei vermutlich korrekter
>   Implementierung (siehe oben), aber gegen eine in Matrix §6 ausdrücklich hervorgehobene Anforderung.
> - **B-3 (mittel):** `AusgabenApp.initialisieren()` ruft `await ausloeser.beiStart()` **vor** dem
>   Setzen von `repositories`, wodurch der komplette App-Start bis zum Abschluss des ersten
>   Erzeugungslaufs blockiert – entgegen Matrix §3.3 („darf nie eine Kernaktion verzögern"). Die
>   Datei behandelt den strukturell identischen Fall (`PapierkorbBereinigung`) unmittelbar darunter
>   bereits korrekt als entkoppelten `Task { … }`.
>
> **Nachrangige Befunde (im selben Fix-Commit mitzunehmen):**
> - **B-4:** Ein zweiter Auslöser mit *späterem* `heute`, der während eines laufenden Aufrufs
>   eintrifft (z. B. `NSCalendarDayChanged` kurz nach Mitternacht während eines laufenden
>   `beiVordergrund()`), hängt sich laut `laufenderTask`-Semantik an das Ergebnis des *älteren*
>   Laufs an – ein an diesem Tag fälliger Termin wird dadurch nicht sofort, sondern erst beim
>   nächsten Auslöser erzeugt. Kein Datenverlust (rein datumsgetrieben, idempotent), aber eine von
>   ADR-005 §4.5/der Matrix nicht vorgesehene, bislang undokumentierte Verzögerung – bei
>   durchgehendem Vordergrundbetrieb bis zu ca. 24 Stunden. Betrifft in derselben Form
>   `WiederholungsRegelverwaltung.serieAnlegen(...)`/`regelAendern(...)`: Überlappt der Aufruf mit
>   einem bereits laufenden automatischen Lauf, liefert die zugesagte Rückgabe „exakt die im selben
>   Lauf neu erzeugten Ausgaben dieser Serie" fälschlich eine leere Liste.
> - **B-5:** Invariante 11 (jede erzeugte `Ausgabe` trägt `herkunft == .wiederkehrend` und
>   `datum <= heute`) wird von keinem Test explizit behauptet, obwohl im Code korrekt konstruiert.
> - **B-6:** `WiederholungsErzeugungsLaufPersistenzTests` behauptet in der Fehlermeldung „kein
>   doppelt gezählter `lokalerZaehler`-Sprung", prüft das aber nicht – nur `vorkommnisse.count == 3`.
> - **B-7:** Von den laut Matrix §7 Ebene 2 geforderten „vier neuen `*RepositoryPersistenzTests`:
>   Revisionsvergabe" ist die Revisionsvergabe nur für `WiederholungsSerieRepository` tatsächlich
>   geprüft.
>
> **Hinweis, kein Befund (B-8):** Bei `.tage`/`.wochen` mit `.nurAbHeute` verschiebt `erzeugungAb`
> die tatsächliche Kadenz gegenüber dem ursprünglichen Startdatum (matrixkonformes Verhalten, nur
> fachlich diskutabel und bislang undokumentiert) – keine Nachbesserung gefordert.
>
> **Testqualität/Flakiness (Schwerpunkt 5, kein Befund):** Beide Reentranz-Tests (Ebene 1 mit
> `Task.sleep`, Ebene 2 gegen echtes SwiftData) sind so konstruiert, dass eine denkbare
> Timing-Ungenauigkeit ausschließlich zu einem falschen **Rot** führen könnte, nie zu einem falschen
> Grün, das einen echten Sperren-Defekt verdeckt – der Ebene-1-Test hat zusätzlich fünffachen
> Zeitspielraum (150 ms Verzögerung vs. 30 ms Vorlauf). Kein Nachbesserungsbedarf.
>
> **Antwort auf Schwerpunkt 3 (Fachlogik):** Monats-/Jahresende-Grenzfälle (29./30./31., Schaltjahr)
> und Wochenanker-Fälle sind nicht durch eigene P7-Tests dupliziert, sondern bereits vollständig in
> den P1a-Tests von `Wiederholungsintervall`/`Kalendertag` abgedeckt, an die `WiederholungsFaelligkeitsberechnung`
> unverändert delegiert – als Verdacht auf Testlücke geprüft und **nicht bestätigt**. Pausen (auch
> historische), Kündigungsgrenze, Ausnahmebearbeitung, F-16-Nacherzeugungswahl und Revisionsvergabe
> über alle neuen Schreibpfade wurden einzeln am Code nachvollzogen und für korrekt befunden.

## Runde 2 — Gezielte Nachprüfung

**Geprüfter Stand:** `git diff ecbcc41..4b5a180` (Fix-Commit „P7-Nachbesserung Runde 1: B-1 bis B-7
gebündelt behoben"). Ausdrücklich keine zweite Gesamtprüfung – nur die acht nummerierten Befunde aus
Runde 1 sowie durch deren Fix verursachte Regressionen.

**Ergebnis: `APPROVED`**

> - **B-1 – behoben.** `element(mitText: "9,99 €")` → `element(dasEnthaelt: "9,99")`; beide in Runde
>   1 belegten Fehlerursachen (exakter Label-Vergleich, ASCII- statt geschütztem Leerzeichen) sind
>   beseitigt, der Test entspricht jetzt dem Projektmuster. Die entfernte, zu kurz getimte
>   `ueberspringen`-Vorprüfung wird durch die ohnehin vorhandene, stärkere Tab-Existenzprüfung
>   ersetzt. Der vom Hauptagenten gemeldete tatsächliche Simulatorlauf (`TEST SUCCEEDED`) hebt das in
>   Runde 1 offene Ausführungsrisiko auf; der Reviewer hat dies nicht selbst nachvollzogen.
> - **B-2 – behoben, Fixture jetzt nachweislich diskriminierend.** Die neue vierte Serie
>   (`zweiteMitTerminen`) liefert unabhängig nachgerechnet tatsächlich 2 eigene Termine; zusammen mit
>   `mehrereTermine` (3 Termine) schreiben jetzt zwei unabhängige Serien. Eine hypothetische
>   Pro-Serie-Transaktion käme auf zwei `save()`-Aufrufe statt einem und würde durchfallen. Die
>   Erzeugungs-Implementierung selbst blieb laut Diff unverändert (nur Sources-Änderungen sind
>   Doc-Kommentare in `WiederholungsErzeugungsLauf`/`WiederholungsRegelverwaltung`) – reine, jetzt
>   geschlossene Testlücke.
> - **B-3 – behoben, keine neue Nebenläufigkeitsgefahr.** `beiStart()` läuft entkoppelt, analog
>   `PapierkorbBereinigung`. Beide Auslöser (automatischer Start, spätere `serieAnlegen(...)`-Aufrufe)
>   teilen weiterhin dieselbe app-weite Laufsperre; der UI-Test-Seed ruft `lauf.durchfuehren(heute:)`
>   jetzt selbst deterministisch auf, statt sich auf den Hintergrund-Task zu verlassen.
> - **B-4 – behoben (Dokumentation).** Konsistent an drei Stellen (Lauf, Regelverwaltung, Matrix §8)
>   dokumentiert, keine Codeänderung, deckt sich mit dem tatsächlichen (unveränderten) Verhalten.
> - **B-5 – behoben.** Invariante 11 (`herkunft == .wiederkehrend`, `datum <= heute`) wird jetzt mit
>   vorgeschaltetem Nichtleer-Assert geprüft.
> - **B-6 – behoben, erwarteter Wert nachgerechnet korrekt.** `zaehlerVorher + 6` (3 Termine × 2
>   Entitäten) ist ein von der Duplikat-Zählung unabhängiger zweiter Nachweis der Laufsperre.
> - **B-7 – behoben.** Revisionsvergabe bei Neuanlage und Aktualisierung für alle vier Repositories
>   geprüft, Zahlenfolge nachgerechnet konsistent.
> - **B-8 – erwartungsgemäß unverändert**, keine Nachbesserung gefordert.
>
> **Neuer, nachrangiger Hinweis (R-1, kein Blocker):** Durch das entkoppelte `beiStart()` ist nicht
> mehr durch Konstruktion garantiert, dass `AusgabenListeAnsicht`s einmaliges `.task { await laden() }`
> bereits abgeschlossene Hintergrund-Erzeugungen sieht (kein Nachlade-Pfad). Galt für
> `beiVordergrund()`/`beiDatumswechsel()` bereits vorher genauso und ist kein Datenverlust – als
> P8-Folgearbeit eingestuft, zusammen mit B-4 (die Regelverwaltungs-Oberfläche sollte der Liste einen
> Aktualisierungspfad nach einem abgeschlossenen Lauf geben).
>
> Keine weiteren Regressionen; der Änderungsumfang ist exakt auf die acht Befunde begrenzt, Fachlogik/
> Architekturgrenzen/CloudKit-Tauglichkeit aus Runde 1 sind unverändert und nicht neu zu bewerten.

## Endurteil nach Runde 2

**`APPROVED`** (nach Runde 1 `REVISION_REQUIRED`, Runde 2 gezielte Nachprüfung `APPROVED`).

Als P8-Folgearbeit eingestuft (kein P7-Blocker, siehe Matrix §8, Stand Runde 2): das dokumentierte
Verzögerungsfenster der Laufsperre bei überlappenden Auslösern mit unterschiedlichem `heute` (B-4)
sowie ein Aktualisierungspfad für die Ausgabenliste nach einer im Hintergrund abgeschlossenen
Erzeugung (R-1).

## Runde 3 — Gezielte P7-Nachbesserung (B-4 und Ebene-3-Pflichtnachweis, nicht als P8 zurückgestellt)

**Auftrag (Benutzer, nach Runde 2):** B-4 ist noch in P7 zu beheben, nicht als P8-Restpunkt
zurückzustellen: Trifft während eines laufenden Erzeugungslaufs ein Auslöser mit einem *späteren*
`heute` ein, muss nach dem ersten Lauf zuverlässig ein Nachlauf bis zu diesem späteren Datum
erfolgen; gleichzeitige Aufrufer mit demselben oder älterem `heute` teilen weiterhin dieselbe
laufende Task; der Aufrufer mit dem späteren `heute` darf erst zurückkehren, wenn die Erzeugung
mindestens bis zu seinem Datum abgeschlossen ist – geprüft mit einem deterministischen Actor-Test.
Zusätzlich muss der App-Start-UI-Test wieder den tatsächlichen App-Start-Auslöser beweisen: Der
Test-Seed darf nur Stammdaten und eine fällige Serie anlegen, nicht selbst
`WiederholungsErzeugungsLauf.durchfuehren(...)` aufrufen; falls die asynchrone
Hintergrunderzeugung sonst nicht sichtbar wird, ist ein schmaler, P7-konformer Aktualisierungspfad
zu ergänzen. Ausdrücklich kein neues Gesamt-Review und keine neuen Produktfunktionen außerhalb
dieser zwei Befunde.

**Vorgenommene Änderungen:**

- **B-4 behoben in `Sources/AusgabenDomain/Wiederholung/WiederholungsErzeugungsLauf.swift`:**
  `durchfuehren(heute:)` verwaltet jetzt zusätzlich zu `laufenderTask` ein `laufendesHeute` (bis zu
  welchem Datum der aktuell laufende Task tatsächlich erzeugt) und ein `ausstehendesHeute` (das
  jeweils späteste während eines laufenden Laufs zusätzlich angeforderte Datum). Ein Aufrufer mit
  `heute <= laufendesHeute` hängt sich weiterhin unverändert an die laufende Task an. Ein Aufrufer
  mit `heute > laufendesHeute` merkt sein Datum vor, wartet den laufenden Lauf ab (Ergebnis/Fehler
  bewusst ignoriert) und durchläuft danach dieselbe Prüfung erneut (Schleife statt Rekursion, damit
  der Aufrufstapel bei mehreren aufeinanderfolgenden späteren Anfragen nicht wächst) – entweder er
  hängt sich an einen inzwischen bereits gestarteten, ausreichend weit reichenden Nachlauf an, oder
  er startet selbst den Nachlauf mit dem größten inzwischen angeforderten Datum. Zu jedem Zeitpunkt
  läuft weiterhin höchstens eine tatsächliche Ausführung von `vollstaendigenLaufDurchfuehren(...)`
  (Invariante 15 unverändert erfüllt) – der Nachlauf startet erst nach vollständigem Abschluss des
  vorherigen Laufs, nie parallel zu ihm.

  **Beim Implementieren dieser Schleife wurde ein echtes Lebendigkeitsproblem (Livelock) gefunden
  und behoben, kein bloßer Stiltausch:** Ein `await` auf eine bereits abgeschlossene `Task` kann in
  der Swift-Concurrency-Runtime ohne echte Suspendierung zurückkehren. Ohne ein zusätzliches
  `await Task.yield()` nach dem Abwarten des alten Laufs konnte der wartende Aufrufer mit dem
  späteren `heute` den Actor in einer engen Schleife immer wieder sofort erneut betreten, *bevor*
  der ursprüngliche Aufrufer selbst je Gelegenheit bekam, seine eigene Fortsetzung auszuführen und
  `laufenderTask`/`laufendesHeute` zurückzusetzen – empirisch als tatsächlicher Prozess-Hänger
  reproduziert (Testlauf brach nach mehreren Minuten nicht ab), durch Debug-Logging lokalisiert und
  durch das gezielte `Task.yield()` nach dem Abwarten der alten Task behoben (seither über
  mehrfache Wiederholung stabil, siehe unten).
- **Deterministischer Actor-Test ergänzt** (`Tests/AusgabenDomainTests/Wiederholung/WiederholungsErzeugungsLaufTests.swift`):
  `testSpaeteresHeuteWaehrendLaufendemAufrufErzwingtNachlauf` nutzt statt fester `Task.sleep`-Werte
  zwei kleine Hilfs-Actors (`AufrufProtokoll`, `Freigabetor`) mit `CheckedContinuation`, um
  deterministisch zu warten, bis der erste Lauf den Fake tatsächlich betreten hat und dort
  blockiert, bevor der zweite Aufruf mit späterem `heute` ausgelöst wird; kooperative
  `Task.yield()`-Aufrufe statt einer festen Wartezeit geben dem zweiten Aufruf Gelegenheit, seine
  synchrone Prüfung auszuführen, bevor das Tor geöffnet wird – der Doc-Kommentar begründet, warum
  die Testzusicherungen auch bei abweichender Interleaving-Reihenfolge nie fälschlich grün werden
  können. Ergänzend `testGleichesOderAelteresHeuteTeiltWeiterhinDieselbeTask` als Regressionsschutz
  für das unveränderte Anhäng-Verhalten. Über fünf Wiederholungen stabil grün verifiziert.
- **`Sources/AusgabenDomain/Wiederholung/WiederholungsRegelverwaltung.swift`:** Doc-Kommentar
  aktualisiert – `serieAnlegen(...)`/`regelAendern(...)` liefern jetzt auch unter Überlappung
  korrekt die tatsächlich fällig gewordenen Termine, keine bekannte Einschränkung mehr.
- **UI-Test-Pflichtnachweis wiederhergestellt:** `Ausgaben/AusgabenApp.swift`s
  `seedeWiederholungsTestserieFallsAngefordert(...)` legt nur noch Stammdaten und die fällige Serie
  an und ruft `WiederholungsErzeugungsLauf.durchfuehren(...)` nicht mehr selbst auf; die Erzeugung
  läuft ausschließlich über den echten, entkoppelten `beiStart()`-Auslöser.
- **Schmaler, P7-konformer Aktualisierungspfad ergänzt** (notwendig, weil `AusgabenListeAnsicht`
  sonst die im entkoppelten Hintergrund-Task erzeugten Ausgaben nicht zuverlässig sah – derselbe
  Mechanismus schließt nebenbei den bereits in Runde 2 als R-1 dokumentierten Befund):
  `WiederholungsErzeugungsAusloeser` postet nach jedem erfolgreichen automatischen Lauf
  `Notification.Name.wiederholungsErzeugungAbgeschlossen`; `AusgabenListeAnsicht` beobachtet dieses
  Signal zusätzlich zu ihrem bisherigen `.task { await laden() }` und lädt dann neu. Kein neuer
  Bildschirm, keine Regelverwaltungs-UI – reine Beobachtung eines bereits vorhandenen
  NotificationCenter-Musters (analog `NSCalendarDayChanged` in `AusgabenApp.swift`).
- **`WiederholungErzeugungAppStartUITests.swift` läuft jetzt wieder gegen den tatsächlichen
  App-Start-Auslöser** und wurde erneut real auf dem Simulator ausgeführt: **TEST SUCCEEDED**
  (`testFaelligeSerieErzeugtBeimAppStartSichtbareAusgabenOhneManuelleInteraktion`, 10,8 s).

**Verifiziert vor dem Fix-Commit:** `bash scripts/pruefen.sh` vollständig grün (485 Tests, zwei neue
gegenüber Runde 2), der neue Actor-Test fünffach wiederholt ohne Flake, `xcodebuild build-for-testing`
für App-/UI-Test-Target erfolgreich, der App-Start-UI-Test real auf dem Simulator erfolgreich.

**Ergebnis der gezielten Opus-Nachprüfung: `REVISION_REQUIRED`** (geprüfter Stand: `git diff
779fabc..d80de52`).

> **1a. Datumsbezogene Hälfte des B-4-Fixes: korrekt.** Sieben Interleavings durchgespielt;
> Rückgabegarantie, Koaleszenz mehrerer späterer Anfragen zu einem Nachlauf, Invariante 15 und die
> suspendierungsfreie Prüfung/Registrierung bleiben erhalten. Der ursprüngliche Motivationsfall
> (Datumswechsel während laufendem Vordergrund-Auslöser) ist tatsächlich behoben.
>
> **1b. `Task.yield()`-Fix: echt, aber nicht strukturell garantiert (nicht blockierend).** Der
> gemeldete Livelock ist real und die Diagnose zutreffend; `Task.yield()` behebt die Ursache,
> stützt sich aber auf übliches, sprachlich nicht zugesichertes Executor-Verhalten statt auf eine
> strukturelle Garantie. Robusterer Mechanismus benannt: Task-Verkettung (Vorgänger-`await` wandert
> in den Rumpf der neuen Task, Registrierung bleibt synchron und schleifenfrei) oder ein
> Continuation-Handoff. Kein Umbau für P7 gefordert, als P8-Folgearbeit festgehalten.
>
> **1c. Snapshot-Hälfte von B-4 – blockierend:** Rufen `serieAnlegen(...)`/`regelAendern(...)`
> `durchfuehren(heute:)` mit *demselben* `heute` auf wie ein bereits laufender Lauf (der Regelfall,
> da beide `heute` taggenau aus derselben `Uhr` beziehen), greift nur der unveränderte Anhäng-Pfad;
> hat der Laufkörper bereits vollständig gelesen, bevor die soeben committete Serie sichtbar wurde,
> bleibt `neueAusgaben` fälschlich leer. Kein Datenverlust (Erzeugung folgt beim nächsten Auslöser),
> aber `WiederholungsRegelverwaltung.swift` und Matrix §8 behaupteten nach dem Fix-Commit fälschlich
> das Gegenteil („auch unter Überlappung … wider") bzw. führten B-4 als „behoben, nicht mehr offen" –
> die zuvor korrekt eingestandene Grenze war damit aus der P8-Restpunkte-Liste verschwunden.
> Gefordert: reine Dokumentationskorrektur (keine Codeänderung), die beide Ausprägungen von B-4
> sauber trennt und die Snapshot-Hälfte wieder als bekannte, offene Grenze führt.
>
> **2. Determinismus des neuen Tests: stichhaltig, kein Befund.** Alle drei möglichen
> Interleavings durchgezählt (Aufrufer 2 trifft während der künstlichen Blockade / nach Abschluss
> des Laufkörpers, aber vor dessen `defer` / erst nach dem `defer` ein) – in jedem Fall zwangsläufig
> zwei Ausführungen, die zweite mit dem späteren `heute`; ein vakuum-grünes Ergebnis ist
> ausgeschlossen. Regressionstest für den unveränderten Anhäng-Pfad korrekt gewählt.
>
> **3. UI-Test-Fix und Aktualisierungspfad: korrekt, P7-konform, ein neuer nachrangiger Befund
> (R-2).** Beweiskraft wiederhergestellt (echter App-Start-Auslöser statt Ersatzaufruf), Pfad bleibt
> schmal (~21 Zeilen, kein neuer Bildschirm, `AusgabenDomain` unberührt), korrekter Posting-Thread.
> Neuer Befund: `AusgabenListeAnsicht` serialisiert ihre beiden `laden()`-Auslöser (`.task` und das
> neue `.onReceive`) nicht – kein Task-Handle, keine Ladegeneration; im ungünstigsten Fall
> verdrängt ein überholter Durchlauf die gerade sichtbar gewordene neue Ausgabe wieder. Kein
> Datenverlust im Speicher, selbstheilend beim nächsten Laden, als P8-Folgearbeit eingestuft
> (Ladegeneration oder abbrechbarer Task).
>
> Neue Regressionsbefunde außer R-2: keine. Endurteil dieser Runde: `REVISION_REQUIRED`, einzig
> wegen 1c – keine Codeänderung erforderlich, nur eine präzise Dokumentationskorrektur.

## Runde 4 — Gezielte Nachprüfung der Dokumentationskorrektur

**Auftrag (Benutzer):** Ausschließlich die von Runde 3/Punkt 1c verlangte Dokumentationskorrektur
vornehmen – B-4 fachlich in die zwei Ausprägungen aufteilen, jede falsche Zusicherung entfernen,
R-2 sowie die robustere `Task.yield()`-Alternative als P8-Folgearbeit dokumentieren. Keine
Produktivcode- oder Teständerung, kein neues Gesamt-Review.

**Vorgenommene Änderungen (Commit `931b7e8`, `git diff d80de52..931b7e8`):**

- `docs/reviews/p7-akzeptanzmatrix.md` §8: Der „(Behoben, nicht mehr offen)"-Eintrag für B-4 durch
  einen „(Teilweise behoben)"-Eintrag ersetzt, der beide Ausprägungen einzeln mit korrektem Status
  führt; R-2 und die `Task.yield()`-Einschränkung als eigene, neue Punkte ergänzt.
- `Sources/AusgabenDomain/Wiederholung/WiederholungsRegelverwaltung.swift`: Klassenkommentar
  umgeschrieben – die zu allgemeine Aussage entfernt, stattdessen beide Fälle (älteres `heute` vs.
  gleiches `heute`) einzeln und korrekt beschrieben.
- `Sources/AusgabenDomain/Wiederholung/WiederholungsErzeugungsLauf.swift`: Kommentar direkt bei der
  `Task.yield()`-Stelle ergänzt (Einschränkung + Folgearbeit), reiner Kommentar.
- `Ausgaben/AusgabenListe/AusgabenListeAnsicht.swift`: R-2 zusätzlich lokal am betroffenen
  `.onReceive(...)` dokumentiert.

Verifiziert vor dem Commit: `bash scripts/pruefen.sh` weiterhin grün mit identisch 485 Tests (keine
Verhaltensänderung).

**Ergebnis der gezielten Opus-Nachprüfung: `APPROVED`.**

> Maschinell nachgewiesen, dass in den drei geänderten Quelldateien ausschließlich Kommentar- oder
> Leerzeilen verändert wurden – keine einzige ausführbare Anweisung, keine Signatur. Jede neue
> Sachaussage wurde gegen das in Runde 3 verifizierte Codeverhalten geprüft und für korrekt und ohne
> Überzeichnung befunden: Die datumsbezogene Ausprägung ist zutreffend als behoben beschrieben, die
> Snapshot-Ausprägung präzise und ohne Untertreibung als weiterhin offen; kein Widerspruch zur
> Typdokumentation von `WiederholungsErzeugungsLauf`. Alle drei geforderten Punkte (B-4 sauber
> aufgeteilt, falsche Zusicherung entfernt, R-2 und die `Task.yield()`-Alternative als P8-Folgearbeit
> dokumentiert – Letzteres sowohl zentral in Matrix §8 als auch lokal am Code) sind erfüllt. Keine
> neuen Befunde außer zwei rein kosmetischen Beobachtungen ohne Handlungsbedarf (Einrückung eines
> Schlusssatzes; R-2 nennt nur den folgenreicheren der zwei möglichen Verschränkungsausgänge).
>
> Als offen vermerkt (kein Blocker, außerhalb dieser Runde): Ein vorbestehendes, in P7 nicht
> erreichbares Verhalten – Abbruch eines Aufrufers während `await neuerTask.value` räumt die Sperre,
> während der Laufkörper noch läuft (keine kooperativ abbrechbaren Aufrufer in P7) – ist bewusst
> nicht in Matrix §8 vermerkt, da in P7 nicht auslösbar; für die P8-Planung vorzumerken.

## Endurteil

**`APPROVED`** (Runde 1 `REVISION_REQUIRED` → Runde 2 `APPROVED` → Runde 3 `REVISION_REQUIRED`
→ Runde 4 `APPROVED`).

Als P8-Folgearbeit dokumentiert (`docs/reviews/p7-akzeptanzmatrix.md` §8, kein P7-Blocker):

1. Snapshot-Ausprägung von B-4 – `serieAnlegen(...)`/`regelAendern(...)` mit gleichem `heute` wie
   ein bereits laufender automatischer Lauf können fälschlich eine leere `neueAusgaben`-Liste
   liefern, obwohl die Erzeugung selbst beim nächsten Auslöser idempotent nachgeholt wird.
   **Geschlossen in P8** (Generationskennung, `WiederholungsErzeugungsLauf`/
   `WiederholungsRegelverwaltung`; siehe unten).
2. Die Lebendigkeit der Nachlauf-Schleife in `WiederholungsErzeugungsLauf` stützt sich auf übliches
   Executor-Verhalten statt auf eine strukturelle Garantie – Task-Verkettung oder
   Continuation-Handoff wären robuster. **Geschlossen in P8** (Kettenspitzen-Modell statt Schleife,
   deterministisch getestet; siehe unten).
3. R-2 – `AusgabenListeAnsicht` serialisiert ihre beiden `laden()`-Auslöser nicht. **Geschlossen in
   P8** (eigenständiger, getesteter `Ladekoordinator`-Typ; siehe unten).
4. Abbruchverhalten der Laufsperre bei kooperativ abbrechbaren Aufrufern (in P7 nicht erreichbar,
   für P8 relevant, sobald `WiederholungsRegelverwaltung` aus einer abbrechbaren `.task` aufgerufen
   wird). **Geschlossen in P8** (Actor-Test belegt: Laufkörper läuft trotz Abbruch eines Warters bis
   zum Ende durch, Sperre wird nicht vorzeitig geräumt; zusätzlich läuft kein P8-UI-Aufrufer über
   einen an die View-Lebensdauer gebundenen `.task`; siehe unten).

### Status seit P8 (auf ausdrücklichen Benutzerauftrag vorgezogen, nicht als Restpunkt zurückgestellt)

Alle vier oben genannten Punkte sind vor der eigentlichen P8-UI-Implementierung verbindlich behoben
worden – Entscheidungen, Invarianten und Pflichttests dazu stehen in
`docs/reviews/p8-akzeptanzmatrix.md` Abschnitt 3.4 und in der gleichlautenden „Status seit P8"-Notiz
in `docs/reviews/p7-akzeptanzmatrix.md` §8. Kurzfassung:

- **Punkt 1 (Snapshot):** `WiederholungsErzeugungsLauf.generationNachSchreibenErmitteln()` liefert
  nach einem Schreibvorgang die Kennung, die ein danach registriertes Segment mindestens tragen
  wird; `WiederholungsRegelverwaltung` liest sie nach dem eigenen Schreibvorgang und erzwingt damit
  bei Bedarf ein neu registriertes Segment, selbst wenn `heute` bereits abgedeckt wäre.
- **Punkt 2 (Nachlauf-Sperre):** Ein Kettenspitzen-Modell ersetzt die frühere, auf `Task.yield()`
  gestützte Schleife – jeder unzureichende Aufrufer verkettet ein eigenes Segment an die dann
  aktuelle Kettenspitze. Eine erste Zwischenfassung mit einem koaleszierenden `ausstehendesHeute`
  schloss den Fall mehrerer dicht aufeinanderfolgender Anforderungen noch nicht vollständig
  (Benutzerbefund vor der P8-UI-Phase); das Kettenspitzen-Modell schließt ihn strukturell, belegt
  durch einen deterministischen Drei-Segment-Actor-Test über einen `@testable`-Testhaken (kein
  `Task.yield()`/Timing).
- **Punkt 3 (R-2):** Ein eigenständiger, unabhängig getesteter `Ladekoordinator`-Typ serialisiert
  `AusgabenListeAnsicht`s `laden()`-Aufrufe; vier deterministische Unit-Tests im zuvor leeren
  `AusgabenTests`-Target.
- **Punkt 4 (Cancellation):** Ein deterministischer Actor-Test belegt das geforderte Verhalten.

Verifiziert über die vollständige SPM-Suite, `bash scripts/pruefen.sh` sowie den realen
`WiederholungErzeugungAppStartUITests`-Simulatorlauf.
