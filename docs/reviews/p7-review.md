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

Wird nach dem gebündelten Fix-Commit ergänzt (nur die oben nummerierten Befunde und durch deren Fix
verursachte Regressionen, kein erneuter Gesamt-Review).
