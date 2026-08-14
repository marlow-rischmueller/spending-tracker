# Opus-Review: P4-Nachbesserung – Atomarer Abschluss der Ersteinrichtung

Pflicht-Review nach `CLAUDE.md` §8 (repositoryübergreifender, datenintegritätskritischer
Schreibvorgang – riskant und schwer reversibel). Vom Hauptagenten dokumentiert; Opus selbst legt
keine Dateien an.

## Ausgangsbefund

Nach dem Commit von P4 (`9280f6d`, „P4: Stammdaten und Einrichtungsablauf") wurde festgestellt: Die
Ersteinrichtung (F-01) speicherte die neun Standardkategorien einzeln über neun separate
`KategorieRepository.speichern(...)`-Aufrufe. Jeder Aufruf war für sich atomar, die Gesamtmenge
nicht – ein Fehler zwischen zwei Aufrufen konnte dauerhaft unvollständige Standardkategorien
hinterlassen, während `AusgabenApp.initialisieren()` bereits einen nichtleeren Kategorienbestand als
abgeschlossene Einrichtung wertete. Der Fehlzustand wäre nie behoben worden. Bei den im
Einrichtungsablauf optional eingetragenen Zahlungsquellen bestand strukturell derselbe Fehler.

## Runde 1 — Erstprüfung

**Auftrag:** Unabhängige, rein lesende Prüfung der Nachbesserung: neues Protokoll
`ErsteinrichtungAbschluss` (`Sources/AusgabenDomain/Einrichtung/`), atomare SwiftData-Umsetzung
(`Sources/AusgabenPersistenz/ErsteinrichtungAbschluss+SwiftDataSpeicher.swift`), Umbau von
`StammdatenEinrichtung`, angepasste App-Schicht (`AusgabenApp`, `EinrichtungAnsicht`,
`AppRepositories`), neue Fehlerinjektionstests sowie die zugehörige Dokumentation – gegen
`repository-vertraege.md`, `persistenz-schema.md`, ADR-003 und ADR-009.

**Geprüfter Stand:** Vollständiger, uncommitteter Arbeitsbaum-Diff gegenüber `9280f6d` (dem
P4-Commit).

**Ergebnis: `REVISION_REQUIRED`**

> **B-1 – Testaussagekraft, blockierend:** Die Nachbesserung schwächte die einzige Prüfung der
> F-01-Anforderung „Reihenfolge ist zugleich die vorgegebene `sortierung`" ab: Der Domain-Test
> verglich Namen nur noch als `Set` und `sortierung`-Werte nur noch als `Set(0..<9)`, statt die
> Paarung Name↔`sortierung` exakt zu prüfen. Eine verdrehte oder vertauschte `sortierung` (z. B.
> „Sonstiges" nicht mehr an letzter Stelle) wäre unentdeckt geblieben, obwohl sie leicht
> verankerbar gewesen wäre (`alle(...)` liefert deterministisch aufsteigend sortiert).
> `docs/testing/README.md` war im selben Diff auf den schwächeren Test nachgezogen worden.
>
> **B-2 – Architektur/Nebenläufigkeit, blockierend:** Zwischen der Idempotenzprüfung
> (`KategorieRepository.alle(...)`) und dem atomaren Schreiben lagen zwei getrennte,
> aktor-isolierte, aber nicht gemeinsam atomare Schritte (TOCTOU). Zwei zeitgleiche Aufrufe hätten
> beide einen leeren Bestand sehen und beide schreiben können – dieselbe Fehlerklasse wie der
> ursprüngliche Bug, nur eine Ebene höher. In P4 durch UI-Gating unwahrscheinlich, aber weder
> geschlossen noch als bekannte Grenze dokumentiert.
>
> **Nachrangig (kein Nachbesserungsbedarf verlangt, aber vermerkt):** ungetesteter, faktisch
> unerreichbarer Vorbereitungsfehler-Pfad; keine Ersteinrichtung bei bereits erhöhtem
> `lokalerZaehler` getestet; No-op-Fall (`abschliessen` liefert `false`) wurde vom Aufrufer
> stillschweigend ignoriert, eingetragene Zahlungsquellen wären verloren gegangen (N-2); vorbestehende
> Namensdubletten im Zahlungsquellen-Entwurf (N-3); bekannter SIGSEGV im parallelen Testmodus,
> umgangen durch `--no-parallel` (N-4); ein Satzbaufehler in `persistenz-schema.md` (N-5).
>
> **Bewertung der Kernfragen:** Zuschnitt eng auf P4, keine generische Transaktionsschnittstelle;
> Atomaritätszusicherung selbst korrekt (Rollback-Pfad, fortlaufende Revisionsvergabe über mehrere
> Entitäten hinweg empirisch belegt); die vier vom Nutzer geforderten Testfälle inhaltlich
> abgedeckt; Persistenztests aussagekräftig, nicht dekorativ (insbesondere die Prüfung über einen
> frischen `SwiftDataSpeicher` gegen denselben `ModelContainer`).

Vollständiger Wortlaut im Session-Transkript des Hauptagenten; obiges ist die vom Hauptagenten
erstellte Zusammenfassung der wesentlichen Befunde.

## Nachbesserung nach Runde 1

- **B-1:** Exakte Reihenfolgeprüfung in `StammdatenEinrichtungTests.swift` und
  `ErsteinrichtungAbschlussPersistenzTests.swift` wiederhergestellt (`map(\.name) ==`,
  `map(\.sortierung) == Array(0..<…)` statt `.sorted()`/`Set(...)`); zusätzlich Zahlungsquellen- und
  Idempotenz-Vergleiche von `.sorted()`/`Set` auf exakte Reihenfolge/Liste umgestellt.
  `docs/testing/README.md` entsprechend zurückformuliert.
- **B-2:** Strukturell geschlossen, nicht nur dokumentiert. Die Idempotenzprüfung wurde aus
  `StammdatenEinrichtung` entfernt (kein `KategorieRepository` mehr als Abhängigkeit) und in
  `ErsteinrichtungAbschluss.abschliessen(...)` selbst verlegt: `SwiftDataSpeicher`s Umsetzung prüft
  jetzt `zeileExistiert(FetchDescriptor<SDKategorie>())` als erste Anweisung vor jeder
  Kontextmutation, in derselben aktor-isolierten Methode wie das abschließende
  `sichernMitRollback()`. Der gesamte Methodenrumpf enthält kein einziges `await` und suspendiert
  daher nie – ein zweiter, zeitgleicher Aufruf desselben Actors kann strukturell nicht zwischen
  Prüfung und Schreiben eintreten. Neuer Test `testGleichzeitigeAufrufeVerhindernDoppeltenBestand`
  (zwei `async let`-Aufrufe auf demselben `SwiftDataSpeicher`) bestätigt das.
- **N-2:** `EinrichtungAnsicht` prüft jetzt den `Bool`-Rückgabewert von `abschliessen(...)`; bei
  einem unerwarteten No-op wird eine Fehlermeldung gezeigt statt still zu schließen und eingetragene
  Zahlungsquellen zu verwerfen.
- `docs/architecture/repository-vertraege.md` und `docs/architecture/persistenz-schema.md` um
  Abschnitte zur B-2-Nachbesserung ergänzt (inklusive der korrigierten Formulierung aus N-5).
- N-1, N-3, N-4 bewusst nicht verändert (vom Reviewer als nachrangig/vorbestehend/kein
  Handlungsbedarf eingestuft).

## Runde 2 — Nachprüfung

**Hinweis zur Sitzung:** Die erste Nachprüfungs-Sitzung wurde durch einen technischen Fehler
(„Your computer went to sleep mid-response") unmittelbar vor der mechanischen Verifikation der
Suspensionspunkt-Behauptung unterbrochen. Sie wurde mit genau dieser offenen Prüfung fortgesetzt,
keine neue Prüfung von vorn.

**Ergebnis: `APPROVED`**

> **B-1 bestätigt geschlossen:** Name↔`sortierung`-Paarung wieder verankert, auf dem sortiert
> zurückgelieferten Bestand beider Test-Doppelgänger; Zahlungsquellen-Reihenfolge und
> Idempotenz-Vergleich zusätzlich über die ursprüngliche Anforderung hinaus verschärft.
>
> **B-2 bestätigt geschlossen, strukturell:** Die Suspensionspunkt-Behauptung wurde eigenständig
> mechanisch verifiziert (Grep auf `await` in `ErsteinrichtungAbschluss+SwiftDataSpeicher.swift`:
> kein Treffer im Methodenrumpf; alle sieben transitiv aufgerufenen Helfer als synchron
> nachgewiesen). Der Rumpf zwischen Guard und `sichernMitRollback()` ist damit beweisbar
> unterbrechungsfrei – ein Beweis aus der Sprachsemantik, der Test ist Bestätigung, nicht
> Grundlage. Fünf aufeinanderfolgende Läufe des neuen Nebenläufigkeitstests: stabil grün.
>
> **Keine blockierenden neuen Probleme durch die Nachbesserung.** Drei nachrangige Beobachtungen
> ohne Handlungsbedarf für dieses Paket: Der `SpeicherFake`-Dokukommentar behauptete zunächst
> dieselbe Reentrancy-Zusicherung wie die echte Umsetzung, obwohl der Fake sie (wegen `await` in
> seinen `speichern(...)`-Schleifen) nicht leistet – zusätzlich vom Hauptagenten präzisiert;
> der neue Nebenläufigkeitstest ist naturgemäß ein Rauchtest (scheduling-abhängig, nicht
> deterministisch rot bei verletzter Invariante) – die eigentliche Absicherung ist die Abwesenheit
> von `await`, nicht der Test; der No-op-Zweig in `EinrichtungAnsicht` ruft `onAbgeschlossen()`
> nicht auf, was für einen nur durch Programmfehler erreichbaren Zustand vertretbar ist.
>
> **Verbleibendes Risiko (bewusst in Kauf genommen):** ungetesteter Vorbereitungsfehler-Pfad und
> Ersteinrichtung bei bereits erhöhtem `lokalerZaehler` (N-1, geringes Risiko); vorbestehende
> Namensdubletten im Zahlungsquellen-Entwurf (N-3); SIGSEGV im parallelen Testmodus, umgangen durch
> `--no-parallel` (N-4, vorbestehend); Inhalt/Umfang von `StandardKategorien.alle` testseitig nicht
> gepinnt (vorbestehend); die Grundannahme, dass `context.rollback()` nach einem fehlgeschlagenen
> `save()` verlässlich alles zurücknimmt, ist nur über eine Fehlerinjektion vor dem echten `save()`
> geprüft, nicht über einen echten `ModelContext.save()`-Fehlschlag (seit P3 bewusst akzeptierte
> Grenze von Unit-Tests).

Vollständiger Wortlaut im Session-Transkript des Hauptagenten; obiges ist die vom Hauptagenten
erstellte Zusammenfassung der wesentlichen Befunde.

## Finales Urteil

**APPROVED.** Beide blockierenden Befunde (B-1, B-2) sind behoben und unabhängig nachgeprüft; B-2
ist nicht nur dokumentiert, sondern strukturell und beweisbar geschlossen (kein Suspensionspunkt im
kritischen Methodenrumpf). Die Nachbesserung führt keine neuen blockierenden Probleme ein. Vor dem
Commit lief `bash scripts/pruefen.sh` erfolgreich (263 Tests in 35 Suiten), ebenso die betroffenen
XCUITests (`EinrichtungUITests`, `VerwaltungUITests`, 9/9) ohne Regression.
