# P9-Akzeptanzmatrix: Übersicht, Suche und Auswertungen

- Version: 1.4 (Gebündelte Nachbesserung nach gezielter Opus-Nachprüfung Runde 2,
  `docs/reviews/p9-review.md` Abschnitt „Runde 2 – gezielte Opus-Nachprüfung", Befund N-1/N-2: Der in
  Runde 1 zur Behebung von I-1 eingeführte Existenz-Fetch über `suchen(AusgabenFilter(), limit: 1)`
  materialisierte auf dem 25.000-Ausgaben-Referenzbestand den gesamten nicht gelöschten Bestand, bevor
  er auf eine Zeile gekürzt wurde (Median ~790 ms) – genau die Kostenstelle, die K14/Entscheidung 13
  eigentlich beseitigen sollte. Ersetzt durch den eigenen, SQL-eingegrenzten Vertrag
  `AusgabeRepository.gibtEsAktiveAusgabe()` (Median ~0,13 ms), der nur noch aufgerufen wird, wenn das
  gefilterte Ergebnis leer ist. Invariante 1 unten um eine eng gefasste, geprüfte Ausnahme für genau
  diese eine filterunabhängige Existenzfrage ergänzt (N-2) – keine allgemeine Aufweichung von UC-09.
  N-3 bis N-10 aus derselben Nachprüfung sind laut CLAUDE.md §8 keine Blocker (kein Datenverlust, kein
  Sicherheitsrisiko, kein Architekturbruch, kein Scope-Bruch, keine unerfüllte explizite Anforderung)
  und bleiben dokumentierte Folgearbeit, siehe `docs/reviews/p9-review.md`. Die vorherige
  Version-1.3-Historie (Abschnitt 7 bereinigt – „größte Einzel-Ausgaben" gehört laut Entscheidung 6 zum
  zweiten Pflichtbudget, nicht in die dritte Messung (Befund I-2(i)); Nachtrag 4a zu Entscheidung 4
  dokumentiert den bereits umgesetzten Standard-Zeitraumwechsel der Ausgabenliste auf `aktuellerMonat`
  (Befund I-1)) bleibt unverändert gültig; die davor liegende Version-1.2-Historie (K14-Nachtrag
  nach REPLAN_REQUIRED: Entscheidung 16 – Sortier-Vorextraktion in `AusgabeRepository.suchen(...)` als
  Ersatz der bisherigen direkten Sortierung auf `@Model`-Objekten, Ursache und Ergebnis der
  K14-Messung ergänzt, fünf verpflichtende Sortier-/Limit-Regressionstests aufgenommen; Korrektur einer
  Falschnummerierung im Replan-Dokument `p9-k14-variante-e-befund.md`, das denselben Schritt
  versehentlich „Entscheidung 17“ nannte – die Matrix selbst ist mit 16 die maßgebliche Nummerierung)
  bleibt unverändert gültig.)
- Status: **IN_PROGRESS.** Version 1.1 war APPROVED; die K14-Messung (Abschnitt 7) verfehlte das
  Auswertungsaggregat (Kalenderjahr) zunächst deutlich (443 ms statt < 250 ms), wodurch das Paket
  laut Entscheidung 12 REPLAN_REQUIRED wurde (Ursachenanalyse: `docs/reviews/p9-k14-replan.md`,
  verworfene Variante B: `docs/reviews/p9-k14-variante-b-befund.md`). Ein isolierter, vorab gemessener
  Prototyp (`docs/reviews/p9-k14-variante-e-befund.md`, APPROVED) belegte, dass eine
  Sortier-Vorextraktion (Entscheidung 16) den Zielwert komfortabel erreicht, ohne Filterung, Mapping,
  `AusgabenSortierung` oder Repository-Verträge zu verändern. Diese Version 1.2 nimmt den Befund in die
  Matrix auf; die zugehörige Umsetzung und Nachmessung gegen den echten Repository-Aufruf ist
  Gegenstand dieses Arbeitsschritts (siehe Abschnitt 7 für die aktualisierten Zielwerte).
- Basis-Commit: `6d53cd2` (P8 vollständig abgeschlossen, `APPROVED`, siehe `docs/reviews/p8-review.md`)
- Bezug: F-17 bis F-20, Produktspezifikation Kapitel 4 „Übersicht und Auswertung“, UC-09,
  `docs/02_spezifikations_review_und_praezisierungen.md` K11/K14, ADR-006 (Uhr/Kalender-Injektion),
  ADR-010 (Projektstruktur, Prüfkette), `docs/architecture/repository-vertraege.md` (Abschnitt
  „Abfragen für `Ausgabe`“), `docs/architecture/persistenz-schema.md` (Abschnitt „Nicht Teil dieses
  Pakets“, K14-Restpunkt).

---

## 1. Entscheidungen dieses Entwurfs (zur Prüfung)

1. **Der gemeinsame Filtertyp existiert bereits (`AusgabenFilter`, Vorpaket zu P3) – P9 baut darauf
   auf, statt ihn neu zu entwerfen.** `AusgabeRepository.suchen(_:sortierung:limit:)` ist seit dem
   Vorpaket zu P3 die einzige Abfragestelle für Ausgaben und deckt bereits alle in F-20 geforderten
   Filterdimensionen ab (Zeitraum, Kategorie, Unterkategorie, Händler, Zahlungsquelle, Herkunft,
   Volltext, Papierkorb). P9 fügt keine neuen Filterfelder hinzu, sondern die fehlende Fachlogik
   (Aggregation, Vergleichszeitraum) und die Oberfläche darüber.
2. **Neuer, persistenzfreier Domänentyp `AuswertungsFilterkontext`** (`Sources/AusgabenDomain/Auswertung/`)
   bündelt die Filterfelder **ohne** den Zeitraum (`kategorieID`, `unterkategorieID`, `haendlerID`,
   `zahlungsquelleID`, `herkunft`, `volltext`) zusammen mit einer `Auswertungszeitraumart`. Zwei
   Methoden leiten daraus ab: `aktuellerFilter(heute:) -> AusgabenFilter` und
   `vorperiodeFilter(heute:) -> AusgabenFilter` – **beide aus demselben gespeicherten Zustand**, nie
   durch manuelles Kopieren einzelner Felder an zwei Stellen im Aufrufercode. Das ist die strukturelle
   Umsetzung von K11/UC-09 („… verwenden immer denselben Filterkontext“): Ein Bug, der Kennzahl und
   Vergleichswert unterschiedliche Filter zuweist, ist damit nicht mehr an einer einzigen Aufrufstelle
   möglich, sondern müsste den gemeinsamen Typ selbst falsch implementieren.
3. **Ein Filterkontext pro Bildschirm, nicht ein einziger app-weiter Zustand.** F-24 führt Übersicht,
   Ausgaben (durchsuchbare Liste) und Auswertungen als drei unabhängig erreichbare Bereiche. K11/UC-09
   sprechen wörtlich von „einer Ansicht“, nicht vom gesamten App-Zustand. Entscheidung: Jeder der drei
   Bereiche hält seinen **eigenen** `AuswertungsFilterkontext`-Wert (Übersicht: fest `aktuellerMonat`,
   kein Nutzer-Picker – siehe Punkt 4; Ausgabenliste: volle F-20-Filterleiste + Volltext; Auswertungen:
   volle F-18-Zeitraumauswahl + Kategorie-Drill-down). Innerhalb eines Bereichs ist die Regel jedoch
   strikt: **jeder** Repository-Aufruf dieses Bereichs (Haupt-Fetch, Top-N-Fetch für „größte/jüngste
   Ausgaben“, Vorperioden-Fetch für den Vergleichswert) leitet seinen `AusgabenFilter` aus demselben
   `AuswertungsFilterkontext`-Wert ab – nie aus einem unabhängig konstruierten. Ein app-weit geteilter
   Zustand über Tab-Wechsel hinweg wäre zusätzliche, von keiner Anforderung verlangte Komplexität
   (CLAUDE.md §6) und stünde im Widerspruch zu „Übersicht ist kompakt“ (Kapitel 4).
4. **Übersicht zeigt immer den aktuellen Monat, ohne eigenen Zeitraum-Picker.** F-17 verlangt „für
   einen Zeitraum“, ohne einen Default oder eine Auswahl zu fordern; Kapitel 4 verlangt ausdrücklich
   „kompakt“. Ein Zeitraumwechsel gehört fachlich zu den Auswertungen (F-18), nicht zur Übersicht.
   Reversible, kleine UX-Entscheidung (CLAUDE.md §13).
4a. **Nachtrag (Opus-Review-Befund I-1, P9 v1.3): Auch die Ausgabenliste (F-20) startet mit dem
    expliziten Standardzeitraum `aktuellerMonat`, nicht mehr mit „alle aktiven Ausgaben“ (P5/F-09).**
    Übersicht, Ausgabenliste und Auswertungen teilen damit dieselbe Grunderwartung „ohne Auswahl zeigt
    der Bildschirm den aktuellen Monat“ (Konsistenz mit Punkt 4 oben). Dieser Wechsel war bereits vor
    Runde 1 im Code umgesetzt und im Testdokument nachgereicht, aber – der eigentliche Befund I-1 –
    nie hier in der Matrix als eigene Entscheidung festgehalten; der zugehörige Leerzustandstext-Fehler
    (`filterIstAktiv` verglich weiterhin gegen diesen neuen Default als „kein Filter aktiv“) ist im
    selben Nachbesserungs-Commit behoben. Reversible, kleine UX-Entscheidung (CLAUDE.md §13), keine
    neue Anforderung.
5. **Einheitliche, reine Aggregationsfunktionen in `Auswertung.swift`** (`Sources/AusgabenDomain/Auswertung/`)
   berechnen aus einer bereits geladenen `[Ausgabe]`-Menge: Gesamtsumme, Anzahl, Verteilung nach
   Hauptkategorie, Verteilung nach Unterkategorie einer gewählten Hauptkategorie (Ausgaben ohne
   Unterkategorie als eigener Posten „ohne Unterkategorie“, F-19), Monatsverlauf, Tagesansicht,
   Aufteilung wiederkehrend/unregelmäßig (`Herkunft`), größte Einzel-Ausgaben (Sortierung/Limit, siehe
   Punkt 6). Reine Funktionen ohne Persistenzbezug – wie `Aenderungskennungsvergabe`/
   `WiederholungsSerieStatus` testbar ohne Fake/SwiftData.

   **Monatsverlauf und Tagesansicht erhalten zusätzlich zu `[Ausgabe]` den konkreten `Kalenderzeitraum`
   als eigenes Argument** – nicht aus der Ausgaben-Menge abgeleitet:
   `monatsverlauf(ausgaben: [Ausgabe], zeitraum: Kalenderzeitraum) -> [Monatssumme]` und
   `tagesansicht(ausgaben: [Ausgabe], monat: Kalenderzeitraum) -> [Tagessumme]`. Grund: Ein
   Kalendermonat bzw. -tag ganz ohne Ausgabe muss trotzdem als Nullwert-Eintrag erscheinen (F-19
   „Monatsverlauf“/„Tagesansicht“ zeigen eine vollständige Zeitachse, keine Lücken). Aus der
   `[Ausgabe]`-Menge allein ließe sich ein Monat/Tag ohne jede Ausgabe nicht von einem außerhalb des
   gewählten Zeitraums liegenden, nicht existierenden Monat/Tag unterscheiden – die Menge enthält per
   Definition keine Nullwerte und ihr minimales/maximales Datum wäre bei lückenhaften Daten (z. B. gar
   keine Ausgabe in der Monatsmitte) ein falscher, zu enger Ersatz für den tatsächlich gewählten
   Zeitraum.
6. **„Größte Einzel-Ausgaben“ und „jüngste Ausgaben“ nutzen den bereits bestehenden `limit`-Vertrag**
   von `AusgabeRepository.suchen(...)` (`sortierung: .betragAbsteigend`/`.datumAbsteigend`, `limit: n`)
   statt eine eigene Sortier-/Begrenzungslogik in `Auswertung.swift` zu duplizieren – exakt der
   Anwendungsfall, für den `limit` laut `repository-vertraege.md` eingeführt wurde. Der dafür
   verwendete `AusgabenFilter` stammt aus demselben `AuswertungsFilterkontext` wie der Haupt-Fetch der
   Ansicht (Punkt 3).
7. **Kreisdiagramm-Drill-down verändert den bestehenden Filterkontext, statt einen zweiten
   Code-/Datenpfad zu öffnen.** Ein Tap auf eine Hauptkategorie im Kreisdiagramm setzt
   `AuswertungsFilterkontext.kategorieID` und löst denselben Neuladevorgang aus wie jede andere
   Filteränderung; der Rücksprung („alle Kategorien“) setzt das Feld zurück auf `nil`. Kein separater
   Zustand für „Drill-down-Ansicht“.
8. **Die durchsuchbare Ausgabenliste (F-20) erweitert die bestehende `AusgabenListeAnsicht`
   (`Ausgaben/AusgabenListe/`), sie wird nicht als Parallelbildschirm neu gebaut.** P5 hat diese Datei
   bewusst ohne Filter/Suche belassen und im Kommentar ausdrücklich auf P9 verwiesen. P9 ergänzt eine
   Filterleiste (Zeitraum, Kategorie/Unterkategorie, Händler, Zahlungsquelle, wiederkehrend/
   unregelmäßig) und ein Suchfeld (Volltext), das bestehende Bearbeiten-Muster
   (`.sheet(item:)`, `ErfassungDetailAnsicht`, F-14-Ausnahme-Routing aus P8) bleibt unverändert.
9. **Ladeserialisierung über denselben `Ladekoordinator` wie in P8.** Ein Filterwechsel während ein
   älterer Ladevorgang noch läuft, darf dessen inzwischen veraltetes Ergebnis nicht mehr anzeigen –
   identisches Muster wie `AusgabenListeAnsicht.laden()` seit der P8-Nachbesserung, kein neuer,
   eigener Mechanismus.
10. **K14 wird in P9 erstmals tatsächlich gemessen, nicht weiter zurückgestellt.** Sowohl
    `persistenz-schema.md“ als auch `projektstruktur.md“ vermerken den 25.000-Ausgaben-Referenzbestand
    seit P3 ausdrücklich als „keine Leistungsmessung in diesem Paket“. Der Benutzerauftrag zu P9 nennt
    den Referenzbestand ausdrücklich als besonders zu prüfen – die Messung ist deshalb Teil dieses
    Pakets, nicht spekulative Vorarbeit. Neuer, deterministischer `ReferenzbestandGenerator`
    (`Sources/AusgabenDomain/Testunterstuetzung/` oder gleichwertig – Sichtbarkeit `public`, damit
    sowohl `AusgabenDomainTests` als auch `AusgabenPersistenzTests` ihn nutzen können, feste Seed-Basis,
    keine `Date()`/`Calendar.current`-Nutzung): 25.000 Ausgaben über 5 Jahre, 40 Kategorien (mit
    Unterkategorien), 300 Händler, wie in K14 spezifiziert.
11. **Performance-Testsuite läuft gegen einen dateibasierten Fixture-Container, nicht gegen einen bei
    jedem Testlauf neu befüllten In-Memory-Container.** Das Einfügen von 25.000 Zeilen bei jedem
    `swift test`-Lauf würde die laut ADR-010 bewusst schnelle Prüfkette spürbar verlangsamen. Analog zum
    bestehenden Muster `Fixtures/SchemaV1/` (Migrationstests) wird der Referenzbestand einmalig über ein
    kleines Erzeugungswerkzeug (Testziel oder `scripts/`-Hilfsskript) in einen Fixture-Store geschrieben
    und dieser eingecheckt; die Performance-Tests öffnen ihn nur lesend und messen ausschließlich die
    Abfragezeit. Miss- und Erzeugungslogik bleiben dennoch vollständig deterministisch nachvollziehbar
    (derselbe `ReferenzbestandGenerator`), falls der Fixture-Store neu erzeugt werden muss.
12. **Nicht erreichte K14-Zielwerte sind ein Blocker für den Abschluss dieses Pakets, keine
    Folgearbeit.** Anders als bisher (`persistenz-schema.md`: „mögliche spätere Optimierung“) ist die
    in `AusgabeRepository+SwiftDataSpeicher.swift` dokumentierte In-Swift-Nachfilterung samt
    Pro-Zeile-JSON-Mapping ein konkretes Risiko bei 25.000 Zeilen, insbesondere für ein
    Auswertungsaggregat, das (anders als eine `limit`-begrenzte Liste) typischerweise **alle** Treffer
    eines Zeitraums laden muss. Wird der Zielwert nicht erreicht, gehört die naheliegende Optimierung
    (z. B. Zeitraum zusätzlich als SQL-Prädikat, siehe Entscheidung 13) zum Scope dieses Pakets.
13. **Falls Optimierung nötig: Zeitraum zusätzlich als SQL-Prädikat, nicht das gesamte Filterset.**
    Der bereits dokumentierte Grund, warum nicht alle Felder in einem `#Predicate` stehen (Compiler-
    Zeitüberschreitung bei vielen optionalen Bedingungen kombiniert), bleibt gültig. `datum` ist jedoch
    ein einzelnes, immer vorhandenes Feld mit einfachem Bereichsvergleich – ein zweites, unabhängiges
    `#Predicate` für den Zeitraum (zusätzlich zum bestehenden Papierkorb-Prädikat) ist die kleinste
    Änderung mit dem größten erwarteten Effekt, weil sie die in Swift weiterzufilternde/-zumappende
    Menge bei einem typischen Auswertungszeitraum (ein Monat oder Jahr von 5 Jahren Bestand) drastisch
    reduziert. Konkrete Umsetzung erst nach Messung (Entscheidung 11/12) – keine Vorab-Änderung ohne
    Beleg, dass sie nötig ist.
14. **Volltext wird zentral normalisiert, nicht nur auf Leere geprüft (Korrektur gegenüber Version
    1.0, die dies fälschlich als bereits erfüllt behauptete).** Bestehender Fehler in
    `AusgabeRepository+SwiftDataSpeicher.swift`: `if let volltext = filter.volltext, !volltext.isEmpty`
    prüft nur auf einen leeren String, nicht auf getrimmten Inhalt. Ein Suchtext aus ausschließlich
    Leerzeichen/Tabs (z. B. `"   "`) besteht `isEmpty` nicht, wird also aktiv als Filter angewendet,
    trifft aber praktisch nie eine Notiz oder einen Händlernamen – aus Nutzersicht ein unerklärter
    Leerzustand statt „kein Textfilter aktiv“. Neue reine Funktion
    `AusgabenSuche.normalisierterVolltext(_ volltext: String?) -> String?`
    (`Sources/AusgabenDomain/Repositories/AusgabenSuchfehler.swift` oder eine neue Datei im selben
    Ordner, analog `validiertesLimit(_:)` – dieselbe Begründung: eine gemeinsame Prüfung statt Kopien
    je Implementierung): trimmt `.whitespacesAndNewlines`, liefert `nil` bei `nil`-Eingabe oder rein
    leerem/whitespace-Ergebnis, sonst den getrimmten String. **Beide** `AusgabeRepository`-
    Implementierungen (`SpeicherFake`, `SwiftDataSpeicher`) rufen ausschließlich diese Funktion auf,
    statt die rohe `!volltext.isEmpty`-Prüfung fortzuführen.
15. **Abhängige Kategorie-/Unterkategorie-Filter werden strukturell konsistent gehalten, nicht durch
    UI-Konvention.** `AuswertungsFilterkontext` setzt `kategorieID`/`unterkategorieID` nicht über
    direkte Feldzuweisung, sondern über eine Methode
    `mitKategorie(_ kategorieID: UUID?, gueltigeUnterkategorienIDs: Set<UUID>) -> AuswertungsFilterkontext`:
    Gehört die aktuell gesetzte `unterkategorieID` nicht zu `gueltigeUnterkategorienIDs`, wird sie auf
    `nil` zurückgesetzt; `kategorieID == nil` erzwingt immer `unterkategorieID == nil` (eine
    Unterkategorie ohne gewählte Hauptkategorie ist im Drill-down-Modell nicht erreichbar). Derselbe
    Weg gilt für den Kreisdiagramm-Drill-down (Entscheidung 7) und dessen Rücksprung – kein separater
    Reset-Code an einer zweiten Stelle. Der Aufrufer (UI) liefert `gueltigeUnterkategorienIDs` aus den
    bereits geladenen `Unterkategorie`-Stammdaten der neu gewählten Kategorie;
    `AuswertungsFilterkontext` selbst bleibt persistenzfrei und kennt keine `Unterkategorie`-Entität.
    Grund: Ohne diese Zusicherung könnte nach einem Kategoriewechsel ein `AusgabenFilter` mit
    `kategorieID`/`unterkategorieID` aus unterschiedlichen Elternkategorien entstehen – laut Kapitel 5
    ist eine Unterkategorie „eindeutig nur innerhalb der Elternkategorie“, ein solcher Filter kann also
    strukturell nie eine Ausgabe treffen und würde dem Nutzer einen unerklärten Leerzustand zeigen,
    statt dass die Oberfläche die Inkonsistenz von vornherein verhindert.
16. **Sortier-Vorextraktion statt direkter Sortierung auf `@Model`-Objekten (K14-Nachtrag nach
    REPLAN_REQUIRED).** `AusgabeRepository.suchen(...)` sortierte die geladenen `SDAusgabe`-Zeilen
    bislang direkt über einen Komparator, der bei jedem Vergleich auf die `@Model`-Eigenschaften
    `datum`/`betragCent`/`id.uuidString` zugreift. Eine gezielte Messung im Zuge der K14-Replan-Klärung
    (`docs/reviews/p9-k14-variante-b-befund.md` Abschnitt 8.3) zeigte: Dieser Sortierschritt, nicht der
    vorgelagerte SwiftData-Fetch, ist mit ~230 von ~443 ms die dominante Kostenstelle des
    Jahres-Auswertungsaggregats gegen den 25.000-Ausgaben-Referenzbestand – wiederholter Zugriff auf
    `@Model`-Eigenschaften während der `O(n log n)`-Vergleiche eines vollständigen Sortiervorgangs
    trägt einen nicht vernachlässigbaren Overhead je Zugriff. **Entscheidung:** Die Sortierschlüssel
    (`datum`, `betragCent`, `id.uuidString`) werden einmalig je Zeile in einen reinen Werttyp
    extrahiert; **dieser** Werttyp-Array wird sortiert, die ursprünglichen `SDAusgabe`-Zeilen
    anschließend per Permutation entsprechend neu angeordnet – kein wiederholter `@Model`-Zugriff
    während der eigentlichen Vergleiche. Ein isolierter, vor der Integration gemessener Prototyp
    (`docs/reviews/p9-k14-variante-e-befund.md`, APPROVED) belegt sowohl die fachliche Gleichheit zur
    bisherigen Sortierung (alle vier `AusgabenSortierung`-Fälle mit Tie-Break, zusätzlich `limit` an
    einer Tie-Grenze – siehe Invariante 14 und Pflicht-Tests) als auch eine Reduktion der vollständigen
    Jahres-Pipeline (Fetch + Sortierung + Mapping + Auswertung) um rund 48 % (~418–428 ms auf
    ~216–219 ms, über drei unabhängige Prototyp-Durchläufe stabil reproduziert). **Keine
    Vertragsänderung:** `AusgabenSortierung` (Domänentyp), die Signatur von
    `AusgabeRepository.suchen(...)`, der `#Predicate`-Filterpfad, das Mapping (`domaene(...)`) und der
    `limit`-Vertrag bleiben unverändert – ausschließlich die interne Umsetzung des Sortierschritts in
    `AusgabeRepository+SwiftDataSpeicher.swift` ändert sich. `SpeicherFake` (Test-Doppelgänger in
    `AusgabenDomainTests`) ist nicht betroffen, da er bereits auf reinen Swift-Werten sortiert.

---

## 2. Ziel

- Übersicht (F-17), durchsuchbare/filterbare Ausgabenliste (F-20) und Auswertungen (F-18/F-19) sind
  über die iPhone-Oberfläche erreichbar und ersetzen die bisherigen Platzhalter.
- Innerhalb jeder Ansicht verwenden Kennzahlen, Listen, Diagramme, Drill-down und Vergleichszeitraum
  strukturell denselben Filterkontext (UC-09) – nicht nur durch Konvention, sondern weil sie denselben
  `AuswertungsFilterkontext`-Wert ableiten.
- Der K11-Vergleichszeitraum ist für alle sieben F-18-Zeitraumarten korrekt und bereits durch
  bestehende Domänentests (`AuswertungszeitraumTests`) abgedeckt; P9 verdrahtet ihn erstmals mit
  echten Daten und einer Oberfläche.
- K14 ist gegen den 25.000-Ausgaben-Referenzbestand als Ende-zu-Ende-Median (Abfrage inkl. Mapping,
  beim Auswertungsaggregat zusätzlich inkl. Aggregation) gemessen; die Zielwerte (gefilterte
  Listenabfrage < 100 ms, Auswertungsaggregat < 250 ms) sind mit dokumentierten Messwerten belegt
  eingehalten.

## 3. Scope

### 3.1 Domäne (`Sources/AusgabenDomain/Auswertung/`) – neue, additive Bausteine

- `AuswertungsFilterkontext.swift` (Entscheidung 2): Zustandstyp + `aktuellerFilter(heute:)` +
  `vorperiodeFilter(heute:)`.
- `Auswertung.swift` (Entscheidung 5): reine Aggregationsfunktionen auf `[Ausgabe]` – Gesamtsumme,
  Anzahl, Verteilung nach Kategorie, Verteilung nach Unterkategorie (mit „ohne Unterkategorie“-Posten,
  F-19), Monatsverlauf, Tagesansicht, wiederkehrend/unregelmäßig-Aufteilung.
- `ReferenzbestandGenerator.swift` (Entscheidung 10): deterministische Testdatenerzeugung, feste
  Seed-Basis, keine `Date()`/`Calendar.current`-Nutzung (Architekturprüfung, ADR-006).
- `AusgabenSuche.normalisierterVolltext(_:)` (Entscheidung 14): kleine, additive Ergänzung im
  bestehenden Repository-Vertragspaket (`Sources/AusgabenDomain/Repositories/`) – kein neuer
  Filtertyp, keine Signaturänderung an `AusgabenFilter`/`AusgabeRepository`.

Keine Änderung an den Feldern/Signaturen von `AusgabenFilter`, `AusgabenSortierung`,
`Auswertungszeitraum`, `AusgabeRepository` – diese Verträge sind bereits vollständig für P9s Bedarf
(siehe Abschnitt 1, Entscheidung 1). Einzige Ausnahme: die Volltext-Normalisierung (Entscheidung 14)
ist ein Bugfix an der bestehenden Vertragsumsetzung, keine Vertragsänderung – `AusgabenFilter.volltext`
bleibt ein unverändert entgegengenommener `String?`.

### 3.2 Persistenz (`AusgabenPersistenz`)

- Keine neue Schemaversion, keine neuen Tabellen – P9 liest ausschließlich über die bestehende
  `suchen(...)`-Implementierung.
- `SwiftDataSpeicher.suchen(...)` ersetzt die rohe `!volltext.isEmpty`-Prüfung durch
  `AusgabenSuche.normalisierterVolltext(filter.volltext)` (Entscheidung 14); `SpeicherFake`
  (`AusgabenDomainTests`-Testhilfe) analog.
- Falls K14 nicht erreicht wird (Entscheidung 12/13): zusätzliches Zeitraum-`#Predicate` in
  `AusgabeRepository+SwiftDataSpeicher.swift`, mit Vorher-/Nachher-Messung im selben Commit belegt.
- Erzeugungswerkzeug bzw. eingecheckter Fixture-Store für den Referenzbestand (Entscheidung 11),
  analog `Fixtures/SchemaV1/`.

### 3.3 UI (`Ausgaben`-App-Target)

| Bildschirm | Zweck | Betroffene F-Nummern |
|---|---|---|
| `UebersichtAnsicht` (ersetzt Platzhalter) | Aktueller Monat: Gesamtausgaben, Vergleich zum Vormonat, Anzahl, Kategorie-Verteilung, jüngste Ausgaben. | F-17 |
| `AusgabenListeAnsicht` (erweitert, Entscheidung 8) | Filterleiste (Zeitraum, Kategorie/Unterkategorie, Händler, Zahlungsquelle, wiederkehrend/unregelmäßig) + Volltextsuche über bestehender chronologischer Liste; Öffnen/Bearbeiten unverändert. | F-20 |
| `AuswertungenAnsicht` (ersetzt Platzhalter) | Zeitraumauswahl (alle sieben F-18-Arten inkl. benutzerdefiniert), Kennzahlen, Kreisdiagramm mit Hauptkategorie→Unterkategorie-Drill-down, Monatsverlauf, Tagesansicht, wiederkehrend/unregelmäßig, größte Einzel-Ausgaben, Vergleichswert zur Vorperiode. | F-18, F-19, UC-09 |

**Neue deutsche Lokalisierungseinträge** in `Localizable.xcstrings` für alle neuen Bildschirmtexte,
Filterbezeichner und Leerzustände (CLAUDE.md §2).

**Diagrammtechnologie:** Swift Charts (`import Charts`, first-party, iOS 26 verfügbar) – keine neue
externe Abhängigkeit; Entscheidung wird beim Bauen final getroffen (kleines, reversibles Detail,
CLAUDE.md §13), da keine Anforderung eine bestimmte Bibliothek vorschreibt.

## 4. Nicht-Scope

- P10 (Geräte-/App-Sperre), CloudKit/P13.
- Neue P8-Fachlogik (Regeln/Wiederholung) – P9 liest Ausgaben unabhängig von `herkunft` über den
  bestehenden Filter, ändert aber nichts an `AusgabenDomain/Wiederholung/`.
- Behebung dokumentierter P8-Folgearbeit (NP-1 bis NP-6, `p8-akzeptanzmatrix.md` §8) ohne separaten
  Auftrag.
- Sankey-Diagramm, Wochenansichten, Budgets, CSV-Export – bereits MVP-Nicht-Ziele (Kapitel 1).
- Zahlungsquelle als eigener Diagramm-Schwerpunkt – Kapitel 4: „filterbar, aber kein eigener
  Diagramm-Schwerpunkt“. Bleibt Filterfeld in der Ausgabenliste, kein eigenes Chart.
- App-weit über Tab-Wechsel hinweg geteilter Filterzustand zwischen Übersicht/Ausgabenliste/
  Auswertungen (Entscheidung 3) – jede Ansicht hat ihren eigenen Filterkontext.
- Navigation von einem Übersicht-Widget direkt in eine vorbefüllte Auswertungen-Ansicht – optionale
  Komfortfunktion, nicht durch F-17/F-19 gefordert; Folgearbeit bei Bedarf.
- Persistenz-seitige SQL-Vorfilterung **aller** Felder – nur bei belegter K14-Notwendigkeit wird der
  Zeitraum zusätzlich vorgefiltert (Entscheidung 13); die übrigen Felder bleiben nach dem bereits
  dokumentierten Muster in Swift gefiltert, solange die Zielwerte eingehalten sind.

## 5. Datenintegritäts- und UX-Invarianten (Pflicht)

1. Jeder Repository-Aufruf einer Ansicht (Haupt-Fetch, Top-N-Fetch, Vorperioden-Fetch) leitet seinen
   `AusgabenFilter` aus genau einem `AuswertungsFilterkontext`-Wert der jeweiligen Ansicht ab – kein
   Aufruf konstruiert Filterfelder unabhängig davon (UC-09, Entscheidung 3).

   **Eng gefasste Ausnahme (Opus-Review-Befund N-2, P9-Nachbesserung Runde 2, Matrix v1.4):** Der
   Aufruf von `AusgabeRepository.gibtEsAktiveAusgabe()` in `AusgabenListeAnsicht.laden()` ist bewusst
   **kein** aus `AuswertungsFilterkontext` abgeleiteter `AusgabenFilter`-Aufruf und keine
   `AusgabenFilter`-Konstruktion – er trägt gar keinen `AusgabenFilter`. Er beantwortet eine einzige,
   strukturell andere Frage: „gibt es überhaupt eine aktive Ausgabe, unabhängig vom aktuellen Filter"
   (für den gefilterten-vs-echten Leerzustandstext, F-20/Befund I-1). Diese Ausnahme ist auf genau
   diese eine, rein lesende Existenzfrage begrenzt – sie erlaubt **keiner** Kennzahl, keinem Diagramm
   und keiner Liste, ihre tatsächlich angezeigten Daten unabhängig vom Filterkontext zu beziehen; UC-09
   bleibt dafür uneingeschränkt in Kraft. Vertrag: `docs/architecture/repository-vertraege.md`,
   Abschnitt „Abfragen für `Ausgabe`".
2. Der Vergleichszeitraum wird ausschließlich über `AuswertungsFilterkontext.vorperiodeFilter(heute:)`
   ermittelt, nie durch eine an zweiter Stelle im UI-Code manuell kopierte Zeitraumberechnung (K11,
   Entscheidung 2).
3. Kreisdiagramm-Drill-down (Hauptkategorie → Unterkategorie) und Rücksprung ändern denselben
   `AuswertungsFilterkontext.kategorieID`/`unterkategorieID` – kein zweiter Datenpfad, keine
   unabhängig gehaltene „Drill-down-Kopie“ des Zeitraums (Entscheidung 7).
4. Ausgaben ohne Unterkategorie erscheinen in der Unterkategorie-Verteilung als eigener Posten „ohne
   Unterkategorie“ der gewählten Hauptkategorie, verschwinden nicht und werden keiner falschen
   Unterkategorie zugeordnet (F-19).
5. Papierkorb-Einträge sind in Übersicht, Auswertungen und der F-20-Liste immer ausgeblendet
   (`AusgabenFilter.nurPapierkorb == false`) – kein neuer Code-Pfad dieses Pakets setzt
   `nurPapierkorb: true`.
6. Nur tatsächlich erzeugte `Ausgabe`-Zeilen fließen in Kennzahlen und Diagramme ein; Vorschau-Termine
   (F-12, nicht erzeugte künftige Instanzen) sind über `AusgabeRepository.suchen(...)` strukturell
   nicht erreichbar und deshalb nie enthalten – belegt durch einen Regressionstest.
7. „Jüngste Ausgaben“ und „größte Einzel-Ausgaben“ verwenden ausschließlich den bestehenden
   `sortierung`/`limit`-Vertrag von `suchen(...)` (inklusive stabiler Sekundärsortierung nach
   `metadaten.id.uuidString`) – keine eigene, abweichende Sortier-/Begrenzungslogik in der UI oder in
   `Auswertung.swift`.
8. Ein Filterwechsel, während ein älterer Ladevorgang derselben Ansicht noch läuft, zeigt niemals das
   veraltete Ergebnis des älteren Durchlaufs an (Ladekoordinator-Muster, Entscheidung 9).
9. Ein ungültiger benutzerdefinierter Zeitraum (Ende vor Start, länger als ein Jahr) löst keine Abfrage
   aus und zeigt eine deutsche Fehlermeldung statt eines Absturzes oder stillen leeren Zustands.
10. K14-Zielwerte (gefilterte Listenabfrage < 100 ms, Auswertungsaggregat < 250 ms bei 25.000
    Ausgaben) sind durch einen automatisierten Test belegt, der gegen den in Entscheidung 11
    beschriebenen Fixture-Bestand misst und bei Überschreitung fehlschlägt (kein rein manueller,
    nicht wiederholbarer Nachweis).
11. Der Vergleichswert (Vorperiode) berechnet einen Prozentwert nur, wenn die Vorperiode ungleich null
    ist; bei einer Vorperiode ohne Ausgaben wird „keine Vergleichsdaten“ angezeigt statt einer
    Division durch null oder eines falschen 100-%-/∞-Werts.
12. Ein Volltext aus ausschließlich Leerzeichen/Whitespace wird identisch zu `nil` behandelt (kein
    Textfilter aktiv) – durchgesetzt durch `AusgabenSuche.normalisierterVolltext(_:)` in **beiden**
    Repository-Implementierungen, nicht durch eine lokale Prüfung in der UI (Entscheidung 14).
13. Ein aus `AuswertungsFilterkontext` abgeleiteter `AusgabenFilter` trägt niemals eine
    `unterkategorieID`, die zu einer anderen als der gesetzten `kategorieID` gehört, und niemals eine
    `unterkategorieID` ohne gesetzte `kategorieID` – durchgesetzt durch `mitKategorie(...)`, nie durch
    direkte Feldmutation in der UI (Entscheidung 15). Gilt gleichermaßen für Drill-down und
    Drill-down-Rücksprung im Kreisdiagramm.
14. Die Sortier-Vorextraktion (Entscheidung 16) liefert für jede der vier `AusgabenSortierung`-Fälle
    exakt dieselbe Reihenfolge wie die bisherige direkte Sortierung – einschließlich des stabilen
    UUID-Tie-Breaks bei Gleichstand im primären Schlüssel und einschließlich der Auswahl bei einem
    `limit`, das mitten durch eine Gleichstandsgruppe schneidet. Filterung, Mapping-Reihenfolge und der
    `limit`-Vertrag selbst bleiben davon unberührt.

## 6. Fehlerfälle (Pflicht)

- Zeitraum bzw. Filterkombination ohne Treffer → Leerzustand mit deutschem Text statt leerer Liste
  ohne Erklärung oder leerem, nicht erklärtem Diagrammbereich.
- Ungültiger benutzerdefinierter Zeitraum (`AuswertungszeitraumFehler.endeVorStart`/
  `.zeitraumLaengerAlsEinJahr`) → deutsche Fehlermeldung im Formular, keine Query.
- Repository-/Persistenzfehler beim Laden (z. B. injizierter Fehler in Tests) → deutsche
  Fehlermeldung, vorherige Anzeige bleibt sichtbar statt eines leeren Bildschirms.
- Drill-down in eine Hauptkategorie ganz ohne Unterkategorien und ohne direkt zugeordnete Ausgaben →
  definierter Leerzustand, kein Absturz des Kreisdiagramms.
- Volltextsuche mit ausschließlich Whitespace → behandelt wie „kein Textfilter“, **nicht** bereits
  bestehendes Repository-Verhalten, sondern eine mit diesem Paket behobene Lücke (Entscheidung 14):
  vorher wurde ein solcher Text aktiv als (praktisch nie treffender) Filter angewendet.
- Vorperiode ganz außerhalb des Datenbestands (z. B. Vorjahr vor der ersten je erfassten Ausgabe) →
  Vergleichswert zeigt „keine Vergleichsdaten“, kein Fehlerzustand und keine falsche Prozentzahl.
- K14-Performance-Test überschreitet einen Zielwert → Testfehlschlag mit den gemessenen Werten in der
  Ausgabe, kein stiller Soft-Fail.

## 7. Performance-Nachweis (Pflicht, K14)

**Messgrenze: Ende-zu-Ende, nicht nur die reine SQL-Abfrage.** Jede K14-Messung umfasst mindestens die
Zeit für `AusgabeRepository.suchen(...)` einschließlich der darin bereits enthaltenen
`AusgabeMapping.domaene(_:)`-Rekonstruktion je Treffer – für das Auswertungsaggregat zusätzlich die
anschließende `Auswertung`-Berechnung (alle in Abschnitt 3.1 genannten Aggregationsfunktionen) auf dem
zurückgelieferten `[Ausgabe]`-Array. Eine Messung, die nur die SwiftData-Fetch-Zeit stoppt und Mapping
oder Aggregation ausklammert, erfüllt K14 nicht – der Zielwert bezieht sich laut
`02_spezifikations_review_und_praezisierungen.md` auf das für die Person tatsächlich spürbare Ergebnis
(gefüllte Liste bzw. fertig berechnetes Diagramm), nicht auf einen internen Teilschritt.

**Ausdrücklich nicht Teil der gemessenen Zeit:** Öffnen/Erzeugen des Fixture-`ModelContainer`s. Beides
sind einmalige Kosten ohne Bezug zum eigentlichen Bedienfall und würden die Messung sonst mit
irrelevantem Rauschen verfälschen.

**Messmethode (Pflicht, damit weder Fixture-Erzeugung noch ein Kaltstart-/JIT-Effekt das Ergebnis
verfälscht):**

1. Der Fixture-`ModelContainer` (Entscheidung 11) wird vollständig geöffnet, **bevor** die Zeitmessung
   beginnt; das Öffnen selbst wird nicht gestoppt.
2. Genau ein ungestoppter Warm-up-Durchlauf desselben Aufrufs (Cache-/JIT-Aufwärmen); sein Ergebnis
   wird verworfen, nicht in die Messung übernommen.
3. Danach mindestens fünf unabhängige, gestoppte Durchläufe. Dokumentiert werden Median, Minimum und
   Maximum – der Median ist robust gegen einzelne durch Systemhintergrundaktivität verursachte
   Ausreißer, ein einzelner Lauf wäre das nicht.
4. Der Test schlägt fehl, wenn der **Median** den jeweiligen Zielwert überschreitet.

**Pflichtmessungen** (gegen den 25.000-Ausgaben-Referenzbestand, `AusgabenPersistenzTests`, Fixture-
Store aus Entscheidung 11):

- gefilterte, gängige Listenabfrage (z. B. ein Kalendermonat + Kategorie): `suchen(...)` inklusive
  Mapping, Median < 100 ms.
- `limit`-begrenzte „jüngste/größte Ausgaben“-Abfrage: `suchen(...)` inklusive Mapping, Median < 100 ms.
- volles Auswertungsaggregat eines Kalenderjahres: `suchen(...)` ohne `limit` inklusive Mapping **plus**
  vollständige `Auswertung`-Berechnung (Gesamtsumme, Verteilung, Monatsverlauf, Tagesansicht,
  wiederkehrend/unregelmäßig), Median < 250 ms. „Größte Einzel-Ausgaben" gehört **nicht** hierher –
  Entscheidung 6 stellt diese Abfrage bereits unter das eigene, zweite Pflichtbudget oben
  (`limit`-begrenzte Abfrage); die dritte Messung darf sie nicht doppelt beanspruchen (Nachbesserung
  zu Opus-Review-Befund I-2(i), P9 v1.3).

**Erreicht mit Entscheidung 16.** Ohne die Sortier-Vorextraktion verfehlte das
Auswertungsaggregat den Zielwert deutlich (Median ~443 ms); mit ihr wird er komfortabel erreicht.
Die tatsächlich gemessenen Werte gegen den echten `AusgabeRepository`-Aufruf (nicht nur den isolierten
Prototyp) sind im Abschlussstand dieses Pakets dokumentiert (siehe `docs/architecture/persistenz-schema.md`
und `docs/testing/README.md`).

**Dokumentationspflicht.** Die tatsächlich gemessenen Werte (Median/Minimum/Maximum je Messung, Datum,
Ausführungsumgebung) werden im Abschlusscommit dieses Pakets festgehalten – nicht nur „Zielwert
eingehalten“, sondern die konkreten Zahlen, damit eine spätere Regression sichtbar wird:
`docs/architecture/persistenz-schema.md` (Abschnitt „Nicht Teil dieses Pakets“ wird entsprechend
aktualisiert bzw. der K14-Punkt als erledigt mit Messwerten markiert) sowie eine neue P9-Testgruppe in
`docs/testing/README.md`.

Kaltstart bis Erfassungsbereitschaft (< 1,5 s) bleibt außerhalb dieses Pakets: laut K14 ein Gerätetest
(P11), keine automatisierte Suite.

## 8. Pflicht-Tests (Übersicht)

### Ebene 1 – `AusgabenDomainTests/Auswertung/`

- `AuswertungsFilterkontextTests`: `aktuellerFilter`/`vorperiodeFilter` übernehmen identische
  Nicht-Zeitraum-Felder; nur der Zeitraum unterscheidet sich; alle sieben `Auswertungszeitraumart`-
  Fälle liefern den nach `AuswertungszeitraumTests` bereits geprüften Vorperiode-Zeitraum unverändert
  weiter (kein zweiter, abweichender K11-Algorithmus). **Abhängige Filter (Entscheidung 15,
  Invariante 13):** Kategoriewechsel setzt eine nicht mehr zu `gueltigeUnterkategorienIDs` gehörende
  `unterkategorieID` zurück; ein Kategoriewechsel, bei dem die bisherige `unterkategorieID` weiterhin
  in `gueltigeUnterkategorienIDs` enthalten ist, behält sie; `mitKategorie(nil, ...)` setzt immer auch
  `unterkategorieID` auf `nil`, unabhängig vom übergebenen `gueltigeUnterkategorienIDs`; Drill-down
  (Hauptkategorie → Unterkategorie derselben Kategorie über `mitKategorie(...)`) und Rücksprung
  (`mitKategorie(nil, ...)`) verwenden denselben Code-Pfad wie ein regulärer Kategoriewechsel.
- `AuswertungTests`: Gesamtsumme/Anzahl auf leerer und nichtleerer Menge; Kategorie-Verteilung inkl.
  Summenkontrolle (Summe der Anteile == Gesamtsumme); Unterkategorie-Verteilung mit „ohne
  Unterkategorie“-Posten; wiederkehrend/unregelmäßig-Summe ergibt zusammen die Gesamtsumme;
  deterministisch mit `TestUhr` und fest konstruierten `Ausgabe`-Werten, keine
  `Date()`/`Calendar.current`-Abhängigkeit. **Monatsverlauf/Tagesansicht (Entscheidung 5):** erhalten
  den Zeitraum als eigenes Argument, nicht aus der Ausgaben-Menge abgeleitet – Regressionstest mit
  einer `[Ausgabe]`-Menge, die z. B. nur Treffer aus der Monatsmitte enthält, prüft, dass trotzdem
  **alle** Monate/Tage des übergebenen `Kalenderzeitraum` als Einträge erscheinen (Monate/Tage ohne
  Treffer mit Summe 0, nicht fehlend) – ein aus `min`/`max` der Treffer implizit abgeleiteter, zu enger
  Bereich wäre der konkrete Fehler, den dieser Test ausschließt.
- `AusgabenSucheTests` (erweitert, Entscheidung 14): `normalisierterVolltext(nil)` liefert `nil`;
  ein leerer String liefert `nil`; ein String aus ausschließlich Leerzeichen/Tabs/Zeilenumbrüchen
  liefert `nil`; ein String mit Rand-Whitespace liefert den getrimmten Kerntext unverändert.
- `ReferenzbestandGeneratorTests`: exakte Anzahl (25.000), Wertebereichsgrenzen (Betrag, Datum
  innerhalb der 5 Jahre, keine Zukunftsdaten), Determinismus (zweimaliger Aufruf liefert identisches
  Ergebnis).

Zusätzlich in den bestehenden Vertragstests (`AusgabeRepositoryVertragsTests`, SpeicherFake,
Entscheidung 14): ein Suchtext aus ausschließlich Leerzeichen liefert dasselbe Ergebnis wie
`volltext: nil`.

### Ebene 2 – `AusgabenPersistenzTests`

- Bestehende `AusgabeRepositoryPersistenzTests` bleiben unverändert grün (keine Vertragsänderung),
  ergänzt um denselben Whitespace-Volltext-Fall wie in den Vertragstests (Entscheidung 14) – belegt,
  dass `SwiftDataSpeicher` dieselbe Normalisierung anwendet wie `SpeicherFake`.
- Neue `AuswertungsPerformanceTests` (oder gleichwertiger Name) gegen den Fixture-Store: die drei in
  Abschnitt 7 genannten Ende-zu-Ende-Messungen inklusive der dort beschriebenen Warm-up-/Median-
  Messmethode.
- Falls Entscheidung 13 (Zeitraum-Prädikat) umgesetzt wird: Regressionstest, dass Ergebnisse mit und
  ohne SQL-Vorfilterung identisch bleiben (gleiche Treffermenge, gleiche Sortierung).
- **Fünf Pflicht-Regressionstests für die Sortier-Vorextraktion (Entscheidung 16), gegen den echten
  `AusgabeRepository`-Aufruf** (nicht gegen eine isolierte Kopie der Sortierfunktion): je ein Fall für
  `datumAbsteigend`, `datumAufsteigend`, `betragAbsteigend`, `betragAufsteigend` mit einer bewusst
  konstruierten Gleichstandsgruppe (identisches Datum bzw. identischer Betrag, unterschiedliche IDs) –
  erwartete Reihenfolge manuell anhand des dokumentierten UUID-Tie-Breaks vorausberechnet, nicht nur
  gegen die vorherige Implementierung verglichen; sowie ein fünfter Fall mit `limit`, das mitten durch
  eine Gleichstandsgruppe schneidet (Auswahl und Reihenfolge müssen exakt den erwarteten zwei
  Gewinnern entsprechen).

### Ebene 3 – `AusgabenUITests`

Neue Dateien `UebersichtUITests.swift`, `AusgabenListeFilterUITests.swift` (erweitert bestehende
`AusgabenListeUITests.swift`, falls sinnvoll getrennt), `AuswertungenUITests.swift`:

- `testUebersichtZeigtGesamtsummeAnzahlUndJuengsteAusgaben` – mit vorbereiteten Testdaten.
- `testAusgabenlisteFilterNachKategorieUndZeitraumSchraenktErgebnisEin`.
- `testAusgabenlisteVolltextsucheFindetHaendlerUndNotiz`.
- `testAusgabenlisteVolltextsucheMitNurLeerzeichenZeigtVollstaendigeListe` (Entscheidung 14) – ein
  Suchtext aus ausschließlich Leerzeichen zeigt die vollständige, ungefilterte Liste statt eines
  Leerzustands.
- `testAuswertungenZeigenGleicheGesamtsummeWieUebersichtFuerDenselbenZeitraum` – expliziter UC-09-
  Regressionstest: Übersicht (aktueller Monat) und Auswertungen (auf aktuellen Monat gestellt) zeigen
  denselben Gesamtsummenwert für dieselben zugrunde liegenden Testdaten.
- `testKreisdiagrammDrillDownZeigtUnterkategorienDerGewaehltenHauptkategorie`.
- `testKategoriewechselInDerAusgabenlisteSetztNichtPassendeUnterkategorieZurueck` (Entscheidung 15,
  Invariante 13) – eine gewählte Unterkategorie verschwindet aus der Filterauswahl, sobald eine andere
  Hauptkategorie gewählt wird, die diese Unterkategorie nicht besitzt.
- `testVergleichszeitraumZeigtKorrektenVorherigenMonat` (K11) sowie ein Fall mit Jahreswechsel.
- `testBenutzerdefinierterZeitraumLehntMehrAlsEinJahrAb`.
- `testLeererZeitraumZeigtLeerzustandOhneAbsturz`.

## 9. Offene Punkte (voraussichtlich nach P9)

- Navigation von Übersicht-Widgets direkt in eine vorbefüllte Auswertungen-Ansicht (Nicht-Scope,
  Abschnitt 4).
- Weitergehende SQL-Vorfilterung einzelner Felder jenseits des Zeitraums, falls künftige
  Referenzbestände (z. B. bei P11-Gerätetests mit noch mehr Daten) das erneut nötig machen.
- Kaltstart-Performance auf echtem Gerät (P11, kein automatisierter Test).
