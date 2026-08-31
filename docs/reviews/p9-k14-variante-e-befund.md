# P9-Replan: Befund Variante E (Sortier-Vorextraktion)

- Status: Prototyp umgesetzt und gemessen, Ergebnis **eindeutig positiv**. Kein Produktivcode
  geändert, keine Änderung an der P9-Akzeptanzmatrix, kein Commit. Konkreter Matrixnachtrag am Ende
  dieses Dokuments **zur Prüfung**, nicht bereits umgesetzt.
- Bezug: `docs/reviews/p9-k14-variante-b-befund.md` Abschnitt 9 (Ursprung von Variante E),
  `docs/reviews/p9-k14-replan.md`, `docs/reviews/p9-akzeptanzmatrix.md` Version 1.1 Abschnitt 7.
- Auftrag: Isolierter Nachweis, ob eine Sortier-Vorextraktion (Sortierschlüssel einmalig in reine
  Werttypen kopieren, nur diese sortieren) die als dominant identifizierte Kostenstelle
  (`sortiereMitTieBreak`, ~230 ms von ~443–478 ms) senkt, ohne die Sortiersemantik zu verändern.

---

## 1. Umsetzung (isoliert, keine Produktivcode-Integration)

Neue Datei `Tests/AusgabenPersistenzTests/ZZPrototypVarianteE.swift` (nicht committet, kein
Bestandteil der regulären Suite):

- `bestehendeSortierung(...)`: **wortgetreue Kopie** von `sortiereMitTieBreak(...)` aus
  `AusgabeRepository+SwiftDataSpeicher.swift` (dort `private`, daher hier dupliziert statt
  importiert – Grundlage für den direkten Vergleich).
- `schnelleSortierung(...)` (Variante E): extrahiert je Zeile einmalig `(index, datum, betragCent,
  id.uuidString)` in einen reinen Werttyp (`Sortierschluessel`), sortiert **nur** diese Werttyp-Liste,
  ordnet die ursprünglichen `SDAusgabe`-Zeilen anschließend per Permutation entsprechend neu an. Kein
  wiederholter Zugriff auf `@Model`-Eigenschaften während der eigentlichen `O(n log n)`-Vergleiche.
- `@testable import AusgabenPersistenz` ausschließlich, um die bestehende, interne
  `domaene([SDAusgabe]) -> [Ausgabe]`-Mapping-Funktion für einen identischen Mapping-Schritt in beiden
  verglichenen Pipelines wiederzuverwenden – keine Änderung an ihr.

## 2. Korrektheitsnachweis: fachliche Gleichheit für jede `AusgabenSortierung`

Alle vier Fälle wurden gegen einen manuell vorausberechneten, erwarteten Ergebnis-Vektor **und** gegen
die wortgetreu kopierte bestehende Implementierung geprüft (nicht nur „beide stimmen überein“, sondern
„beide stimmen mit dem dokumentierten Vertrag überein“):

| Test | Ergebnis |
|---|---|
| `datumAbsteigend` mit Tie (zwei Zeilen, identisches Datum) | ✔ Bestehend, Variante E und manuell vorausberechnete Reihenfolge identisch |
| `datumAufsteigend` mit Tie | ✔ identisch |
| `betragAbsteigend` mit Tie | ✔ identisch |
| `betragAufsteigend` mit Tie | ✔ identisch |
| `limit` an einer Tie-Grenze (3er-Tie-Gruppe, `limit: 2` schneidet mitten hindurch) | ✔ Beide Varianten wählen exakt dieselben zwei Gewinner der Tie-Gruppe (kleinste `uuidString` zuerst) in derselben Reihenfolge |

Zusätzlich in der Leistungsmessung selbst (Abschnitt 3) vorab geprüft, nicht nur an synthetischen
Kleinbeständen: Auf den echten ~4.884 Treffern des 25.000-Referenzbestands liefern beide Pipelines
(Fetch → Sortierung → Mapping) **exakt dieselbe `Ausgabe`-ID-Reihenfolge** (`ausgabenA.map(\.metadaten
.id) == ausgabenB.map(\.metadaten.id)`, geprüft vor jeder Zeitmessung, nicht Teil der gestoppten Zeit).

**Filterung und Fehlerverhalten sind von diesem Prototyp nicht berührt** – `schnelleSortierung(...)`
ersetzt ausschließlich den Sortierschritt nach bereits abgeschlossener Filterung, ändert nichts an
`#Predicate`, `AusgabenFilter`, `AusgabenSuche.validiertesLimit(_:)` oder den bestehenden
Fehlerpfaden.

## 3. Leistungsmessung: vollständige Jahres-Pipeline (Fetch + Sortierung + Mapping + Auswertung)

Gegen denselben 25.000-Ausgaben-Referenzbestand, identischer Zeitraum (Kalenderjahr 2029, ~4.884
Treffer), identischer Fetch (`geloeschtAm == nil && datum` im Jahresbereich) und identische
Auswertungsaufrufe (`Auswertung.gesamtsummeCent/anzahl/verteilungNachKategorie/monatsverlauf/
tagesansicht/herkunftAufteilung`) in beiden Pipelines – Unterschied ausschließlich der Sortierschritt.
Warm-up + 5 Läufe, Median/Minimum/Maximum, drei unabhängige Testdurchläufe:

| Durchlauf | Pipeline BESTEHEND (Median) | Pipeline VARIANTE E (Median) |
|---|---|---|
| 1 | 418,0 ms (Min 416,2 / Max 423,9) | 218,8 ms (Min 215,0 / Max 221,6) |
| 2 | 420,6 ms (Min 419,3 / Max 425,7) | 215,7 ms (Min 215,1 / Max 217,2) |
| 3 | 428,0 ms (Min 423,7 / Max 430,4) | 217,2 ms (Min 215,0 / Max 226,0) |

**Ergebnis eindeutig und über drei unabhängige Durchläufe stabil reproduzierbar:** Variante E senkt
die vollständige Jahres-Pipeline von ~418–428 ms auf ~216–219 ms – eine Reduktion um **rund 48 %** –
und bringt das Auswertungsaggregat damit **komfortabel unter den K14-Zielwert von 250 ms** (Median
konstant ≤ 219 ms, ~31 ms/~13 % Marge zum Zielwert, nicht nur knapp erreicht).

Die drei anderen K14-Pflichtmessungen (gefilterte Listenabfrage, limit-begrenzte Abfrage) sind von
Variante E ebenfalls betroffen (dieselbe `sortiereMitTieBreak`-Funktion), bleiben aber ohnehin bereits
weit unter ihrem Zielwert (15–41 ms, siehe `p9-k14-replan.md` Abschnitt 1.2) – eine weitere Reduktion
dort ändert nichts an der Bewertung, wird im Nachtrag aber der Vollständigkeit halber mitgemessen.

## 4. Einordnung

- **Kein Architekturbruch:** Ausschließlich eine interne Umsetzungsänderung von
  `sortiereMitTieBreak(...)` in `AusgabeRepository+SwiftDataSpeicher.swift`. Weder
  `AusgabenSortierung` (Domänenvertrag) noch die Signatur von `AusgabeRepository.suchen(...)` noch der
  `#Predicate`-Filterpfad ändern sich. Keine Schema-, Migrations- oder Repository-Vertragsänderung.
- **Vereinbar mit K11/UC-09:** Der einzige Filterpfad bleibt unverändert; Variante E betrifft
  ausschließlich den nachgelagerten Sortierschritt.
- **Deutlich kleinerer Eingriff als jede der ursprünglich betrachteten Varianten A/B/D** (siehe
  `p9-k14-replan.md` Abschnitt 4) und – anders als Variante B – tatsächlich wirksam gegen die zuvor
  korrekt identifizierte dominante Kostenstelle.
- **Restrisiko:** `SpeicherFake` (Test-Doppelgänger in `AusgabenDomainTests`) müsste nicht geändert
  werden (er sortiert bereits über reine Swift-Werte, kein `@Model`-Bezug) – nur die
  `SwiftDataSpeicher`-Implementierung wäre betroffen.

## 5. Konkreter Matrixnachtrag (zur Prüfung, nicht umgesetzt)

Vorschlag für einen Nachtrag zu `docs/reviews/p9-akzeptanzmatrix.md`, Version 1.2:

1. **Neue Entscheidung 17 (Ergänzung zu Entscheidung 13):** `sortiereMitTieBreak(...)` in
   `AusgabeRepository+SwiftDataSpeicher.swift` wird auf eine Sortier-Vorextraktion umgestellt
   (Sortierschlüssel `(datum, betragCent, id.uuidString)` einmalig in einen reinen Werttyp kopieren,
   diesen sortieren, Zeilen per Permutation neu anordnen) – Ersatz für die bisherige direkte Sortierung
   auf den `@Model`-Objekten. Grund: gemessene ~48 % Reduktion der Jahres-Pipeline, siehe
   `p9-k14-variante-e-befund.md`. Keine Vertragsänderung (`AusgabenSortierung`, `suchen(...)`-Signatur
   unverändert).
2. **Abschnitt 7 (Performance-Nachweis) aktualisiert:** Auswertungsaggregat-Zielwert (< 250 ms) gilt
   nach dieser Änderung als erreicht (gemessen ~216–219 ms Median über drei Durchläufe); die anderen
   beiden Pflichtmessungen bleiben erreicht.
3. **Neue Pflicht-Tests (Ebene 1 oder 2, `AusgabenPersistenzTests`):** Die fünf in Abschnitt 2 dieses
   Befunds beschriebenen Korrektheitstests (vier `AusgabenSortierung`-Fälle mit Tie plus ein
   `limit`-an-Tie-Grenze-Fall) werden aus dem Prototyp in die reguläre Suite überführt – sie sind
   bereits vollständig geschrieben und grün, keine Neuentwicklung nötig, nur Verschiebung/Bereinigung
   der Prototyp-Kommentare.
4. **Aktualisierte `AuswertungsPerformanceTests`:** Zielwert-Assertion für das Auswertungsaggregat
   bleibt `< .milliseconds(250)` (unverändert – wird jetzt tatsächlich erfüllt statt zu scheitern).
5. **Dokumentation:** `docs/architecture/persistenz-schema.md` „Nicht Teil dieses Pakets“-Eintrag zu
   K14 wird auf „erledigt, siehe P9“ aktualisiert; `docs/testing/README.md` erhält die neue P9-
   Testgruppe.

**Nicht Teil dieses Nachtrags:** jede weitere Optimierung über Variante E hinaus; die in
`p9-k14-variante-b-befund.md` verworfene Variante B bleibt verworfen.

---

Keine automatische Integration. Freigabe für den Matrixnachtrag und die anschließende Umsetzung
(Produktivcode-Änderung an `AusgabeRepository+SwiftDataSpeicher.swift`, Überführung der
Prototyp-Tests, Commit) bitte gesondert erteilen.
