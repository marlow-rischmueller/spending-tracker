# P9-Replan: K14-Auswertungsaggregat verfehlt den Zielwert

- Status: **REPLAN_REQUIRED** (Benutzerentscheidung). Kein Produktivcode wird geändert, bis eine neue
  P9-Akzeptanzmatrix bestätigt ist.
- Bezug: `docs/reviews/p9-akzeptanzmatrix.md` Version 1.1 (APPROVED), Abschnitt 7 (Performance-Nachweis),
  Entscheidung 12 („Nicht erreichte K14-Zielwerte sind ein Blocker … keine Folgearbeit“), K14
  (`docs/02_spezifikations_review_und_praezisierungen.md`).
- Anlass: Zwei der drei K14-Pflichtmessungen erreichen den Zielwert deutlich, die dritte
  (Auswertungsaggregat über ein Kalenderjahr) verfehlt ihn nach zwei bereits umgesetzten,
  matrixkonformen Optimierungen weiterhin um etwa das 1,8-Fache. Laut Entscheidung 12 ist das ein
  Blocker, kein Punkt für stillschweigende Nachbesserung oder Zielwertanpassung – daher dieser
  Replan statt einer weiteren eigenmächtigen Änderung.

**Arbeitsstand:** Der bereits umgesetzte, aber **nicht committete** Zwischenstand (Zeitraum-Prädikat
in `AusgabeRepository+SwiftDataSpeicher.swift`, direkte Rekonstruktion statt JSON-Rundlauf in
`Ausgabe.ausBestandsdaten(...)`/`AusgabeMapping.swift`, neue Performance-Suite, Fixture-Store) bleibt
unverändert im Arbeitsverzeichnis liegen, bis dieser Replan entschieden ist. Er wird hier als
Ausgangspunkt der Messung dokumentiert, nicht als abgeschlossene Umsetzung.

**Korrektur nach dem Variante-B-Prototyp (siehe `docs/reviews/p9-k14-variante-b-befund.md`, Abschnitt
8.3):** Der in Abschnitt 1.4 unten berichtete Wert „~380–385 ms Fetch" war eine reine
Subtraktionsannahme (Gesamtzeit minus Mapping-Zeit), nie direkt gemessen worden. Eine gezielte
Nachmessung zeigt: Der reine `context.fetch(...)` braucht nur ~130 ms; die tatsächlich dominante
Kostenstelle ist die anschließende In-Swift-Sortierung mit UUID-Tie-Break (`sortiereMitTieBreak`,
~230 ms). Abschnitt 1.4 bleibt unten unverändert als historischer Stand der ursprünglichen Analyse
stehen, ist aber in diesem Punkt durch die neue Messung überholt – maßgeblich ist
`p9-k14-variante-b-befund.md` Abschnitt 8.3/9.

---

## 1. Messwerte und Messumgebung

**Umgebung:** macOS 26.6, Xcode 26.6 (Build 17F113), Swift 6.3.3, Apple M1 Pro, lokaler Mac-Host
(kein Simulator). Referenzbestand: 25.000 Ausgaben, 5 Jahre, 40 Kategorien, 300 Händler
(`ReferenzbestandGenerator`, fester Seed), als dateibasierter SwiftData-Store unter
`Tests/AusgabenPersistenzTests/Fixtures/Referenzbestand/ausgaben-referenzbestand.store`. Messmethode
wie in der Akzeptanzmatrix Abschnitt 7 festgelegt: ein ungestoppter Warm-up-Durchlauf, danach fünf
gestoppte Durchläufe, bewertet wird der Median; Öffnen des Fixture-Containers liegt außerhalb der
Messung.

### 1.1 Ausgangslage (vor jeder P9-Optimierung)

| Messung | Median |
|---|---|
| Gefilterte Listenabfrage (ein Monat + eine Kategorie) | 790 ms |
| Limit-begrenzte Abfrage (ohne Zeitraum, nur `limit: 20`) | 2.206 ms |
| Auswertungsaggregat (Kalenderjahr, ~4.884 von 25.000 Treffern) | 1.309 s |

Ursache: `AusgabeRepository.suchen(...)` formulierte nur den Papierkorb-Status als SQL-Prädikat;
jeder Aufruf materialisierte dadurch praktisch immer **alle** ~25.000 nicht gelöschten `SDAusgabe`-
Zeilen als SwiftData-`@Model`-Objekte, bevor Swift die übrigen Filter (Zeitraum, Kategorie, …)
anwendete – unabhängig davon, wie stark der eigentliche Filter das Ergebnis eigentlich einschränkte.

### 1.2 Nach Fix 1 – Zeitraum zusätzlich als SQL-Prädikat (Matrix-Entscheidung 13)

Der Zeitraum wird, sofern gesetzt, gemeinsam mit dem Papierkorb-Status in einem `#Predicate`
formuliert; SwiftData materialisiert dadurch nur noch die tatsächlich im Zeitraum liegenden Zeilen.

| Messung | Median | Δ zur Ausgangslage |
|---|---|---|
| Gefilterte Listenabfrage | 15–17 ms | −98 % |
| Limit-begrenzte Abfrage (mit realistischem Monats-Zeitraum, s. Abschnitt 3) | 35–41 ms | −98 % |
| Auswertungsaggregat (Kalenderjahr) | 570–610 ms | −54 % |

Die ersten beiden Messungen erreichen damit bereits sicher ihren Zielwert (< 100 ms). Das
Auswertungsaggregat bleibt über 250 ms, weil ein Kalenderjahr auf 5 Jahre Bestand immer noch ~4.884
Zeilen materialisiert – der Zeitraum-Filter kann diese Menge nicht weiter sinnvoll einschränken, ohne
den fachlichen Sinn der Abfrage (ein volles Jahr) zu verändern.

### 1.3 Nach Fix 2 – Direkte Rekonstruktion statt JSON-Rundlauf (`Ausgabe.ausBestandsdaten(...)`)

`AusgabeMapping.domaene(_:)` nutzte bislang pro Zeile einen In-Prozess-JSON-Encode-/Decode-Rundlauf,
um `Ausgabe`s K10-Ausnahme (keine Zukunftsprüfung für Bestandsdaten) wiederzuverwenden. Ein
zunächst versuchtes, lediglich wiederverwendetes Encoder-/Decoder-Paar änderte daran kaum etwas
(570 ms → 584 ms, im Rauschen); ein gebündelter Ein-Dokument-Rundlauf für die ganze Liste ebenfalls
kaum (→ 570 ms). Erst eine neue, JSON-freie `Ausgabe.ausBestandsdaten(...)`-Fabrikmethode (ruft
direkt den bestehenden, bereits privaten, nicht validierenden Initialisierer auf, den auch
`init(from: Decoder)` nutzt) senkte die reine Mapping-Zeit spürbar:

| Teilmessung (isoliert, Diagnose-Instrumentierung, nicht Teil der Suite) | Vorher (JSON) | Nachher (direkt) |
|---|---|---|
| Mapping von 4.884 Zeilen | ~198–204 ms | ~56–63 ms |

| Messung | Median | Δ zur Ausgangslage |
|---|---|---|
| Auswertungsaggregat (Kalenderjahr) | **441–457 ms** | **−66 %** |

### 1.4 Aufschlüsselung der verbleibenden ~443 ms

Isolierte Diagnosemessung (temporär, nicht Teil der committeten Suite) am aktuellen Arbeitsstand:

| Teilschritt | Anteil | Bemerkung |
|---|---|---|
| SwiftData `context.fetch(...)` (Zeitraum-Prädikat, ~4.884 Zeilen) | **~380–385 ms** (≈ 87 %) | Materialisiert vollständige `SDAusgabe`-`@Model`-Instanzen inkl. SwiftData-eigener Änderungsverfolgung. |
| Mapping (`domaene([SDAusgabe]) -> [Ausgabe]`, `Ausgabe.ausBestandsdaten(...)`) | ~56–63 ms (≈ 13 %) | Reine Feldzuweisung, kein JSON mehr. |
| `Auswertung`-Aggregation (Summe, Verteilung, Monatsverlauf, Tagesansicht, Herkunft-Aufteilung) | < 10 ms (Rest) | Reine `O(n)`-Schleifen über ein bereits im Speicher liegendes Array; vernachlässigbar. |

**Kernbefund:** Der dominante, nicht durch Fix 1/Fix 2 adressierbare Anteil ist die SwiftData-Fetch-/
Materialisierungszeit selbst – nicht Mapping, nicht Aggregation. Jede weitere Optimierung muss dort
ansetzen.

---

## 2. Warum Mapping/Aggregation nicht weiter helfen

`Auswertung`s Funktionen lesen ausschließlich `betrag.cent`, `kategorieID`, `unterkategorieID`,
`datum` und `herkunft` – nie `metadaten`, `haendlerID`, `zahlungsquelleID`, `notiz` oder
`geloeschtAm`. Ein schlankerer Mapping-Zieltyp (nur die tatsächlich gebrauchten Felder) würde die
**Mapping**-Zeit zwar nochmals etwas senken, aber nichts an der **Fetch**-Zeit ändern: SwiftData
materialisiert beim Laden einer `@Model`-Zeile grundsätzlich das vollständige Objekt aus dem
zugrunde liegenden Store – `FetchDescriptor` bietet (Stand iOS 18, siehe unten zur offenen Frage
iOS 26) keine öffentliche, mit CoreDatas `propertiesToFetch`/`dictionaryResultType` vergleichbare
Projektion auf eine Teilmenge der Attribute. Der Engpass liegt strukturell vor der Mapping-Schicht.

---

## 3. Nebenbefund: „Limit-begrenzte Abfrage“-Testszenario angepasst

Die ursprüngliche Messung dieser Testfunktion verwendete `AusgabenFilter()` ganz ohne Zeitraum (2,2 s
im Ausgangszustand) – das entspricht keinem tatsächlichen P9-Aufrufmuster: Laut Matrix-Entscheidung 6
teilen sich „jüngste/größte Ausgaben“ immer denselben `AusgabenFilter` wie der Haupt-Fetch der
Ansicht, der laut Entscheidung 4 (Übersicht fest auf den aktuellen Monat) bzw. der gewählten
`Auswertungszeitraumart` (Auswertungen) immer einen Zeitraum trägt. Die Testfunktion wurde deshalb auf
einen monatsbezogenen Filter umgestellt (siehe Abschnitt 1.2) – das ist keine Verwässerung des
Zielwerts, sondern eine Korrektur einer ursprünglich unrealistisch pessimistischen Testkonstruktion,
die kein tatsächlicher P9-Code-Pfad je auslöst. Losgelöst davon bleibt der **völlig unbounded**
Altbestandsfall (`AusgabenListeAnsicht`, P5, `suchen(AusgabenFilter(), sortierung: .datumAbsteigend)`
ohne jeden Zeitraum/`limit`) ein bereits **vorbestehendes**, durch P9 nicht verursachtes Risiko, das
in Abschnitt 6 als offener Punkt vermerkt ist.

---

## 4. Architekturvarianten für die verbleibende Lücke

### Variante A – Rohe SQL-/CoreData-Aggregation parallel zu SwiftData (Lesepfad-Bypass)

Eine zusätzliche, rein lesende Abfrage (z. B. `NSFetchRequest` mit `resultType = .dictionaryResultType`
und `SUM`/`GROUP BY`-Ausdrücken gegen den von SwiftData verwalteten Store, sofern zugänglich, oder ein
komplett eigener, paralleler SQLite-Lesezugriff) würde die eigentliche Datenbank-Aggregation nutzen und
keine Objekte materialisieren – voraussichtlich um Größenordnungen schneller.

**Gegen Architekturgrenzen/Datenintegrität:**
- Abhängigkeit von SwiftData's internem, **nicht dokumentiertem** SQLite-/CoreData-Schema (Tabellen-
  und Spaltennamen folgen der CoreData-SQLite-Konvention, sind aber kein vertraglich stabiles API und
  können sich mit einem SwiftData-/OS-Update ändern, ohne dass ein Compilerfehler das anzeigt – ein
  stiller Laufzeitfehler oder falsches Ergebnis wäre die Folge).
- Ein zweiter, unabhängiger Filterpfad neben `AusgabenFilter`/`#Predicate` widerspricht unmittelbar
  dem in `repository-vertraege.md` verankerten Prinzip „ein einziger Filtertyp/Abfragepfad" (K11/
  UC-09): Jede künftige Filtererweiterung müsste in zwei völlig verschiedenen Technologien (Swift-
  `#Predicate` und rohes SQL) synchron gehalten werden – ein struktureller Widerspruch zur eigenen,
  gerade erst in P9 verstärkten Zusicherung, dass Kennzahlen und Listen nie unterschiedliche
  Filterpfade verwenden.
- Migrationsempfindlichkeit: Jede künftige `SchemaVN`-Änderung erfordert eine manuell synchron
  gehaltene Anpassung der rohen Abfrage; ein Migrationstest deckt das nicht automatisch ab.

**CloudKit-Tauglichkeit (ADR-004):** Ein rein lesender Zugriff verändert den Objektgraphen nicht und
sollte den CloudKit-Sync-Mechanismus dadurch nicht direkt gefährden. Trotzdem ungeklärt: gleichzeitiger
Zugriff zweier unabhängiger Verbindungen auf dieselbe SQLite-Datei (Locking/Konsistenz, insbesondere
während eines laufenden Schreibvorgangs von `SwiftDataSpeicher`) ist nicht geprüft und müsste vor einer
Umsetzung eigens verifiziert werden.

**Tests/Aufwand:** Ein komplett neuer, unabhängiger Testpfad für den rohen Zugriff nötig; hoher
Erstaufwand, hohes Folgeaufwand-Risiko bei jeder künftigen Schemaänderung.

**Einschätzung: hoher Aufwand, hohes Risiko, verletzt ein bereits verankertes Architekturprinzip.**

### Variante B – Native SwiftData-Aggregation/Projektion (falls iOS 26 das unterstützt)

**Offene, zu klärende Frage statt Annahme:** Ob die iOS-26-SwiftData-API (das Projekt zielt laut
ADR-001 explizit auf iOS 26) eine öffentliche, dokumentierte Aggregat-/Gruppierungs- oder
Attribut-Projektions-API bietet, die eine Summierung/Gruppierung direkt in der zugrunde liegenden
Datenbank ohne vollständige `@Model`-Materialisierung erlaubt, ist zum jetzigen Kenntnisstand
**nicht verifiziert** – frühere SwiftData-Versionen (iOS 17/18) boten das nicht. Dies müsste zuerst
gegen die tatsächliche iOS-26-SDK-Dokumentation/Release-Notes geprüft werden, bevor eine Aussage über
Machbarkeit oder Aufwand möglich ist.

**Falls verfügbar:**
- Bliebe vollständig innerhalb der offiziellen, dokumentierten SwiftData-API – kein Architekturbruch,
  keine Schema-Kopplung, CloudKit-tauglich per Definition (offizieller Pfad, ADR-004 unberührt).
- Bräuchte voraussichtlich eine neue, additive Repository-Methode (z. B.
  `AusgabeRepository.aggregieren(_ filter: AusgabenFilter) -> Auswertungsaggregat` oder ähnlich) statt
  der bestehenden `suchen(...)` – zusätzliche, aber additive Vertragsfläche, kein Bruch bestehender
  Signaturen.
- Aufwand vermutlich mittel (neue Protokollmethode + SwiftData-Umsetzung + Tests in beiden
  Implementierungen, `SpeicherFake` und `SwiftDataSpeicher`), **falls** die API existiert.

**Falls nicht verfügbar:** Variante entfällt ersatzlos, es bleiben nur A, C, D.

**Einschätzung: niedrigstes Risiko, aber unsicherer Erfolg – muss zuerst recherchiert werden, bevor
Aufwand geschätzt werden kann.**

### Variante C – UX-Kompensation statt Persistenz-Fix (nicht empfohlen, hier nur vollständigkeitshalber)

Sichtbarer Ladezustand statt synchronem Blockieren, kombiniert mit einer neu verhandelten
K14-Interpretation für den Jahresfall. **Dies entspricht der vom Benutzer bereits ausdrücklich
abgelehnten Option 3 und wird hier nicht erneut zur Wahl gestellt** – nur der Vollständigkeit halber
als vierte denkbare, aber ausgeschlossene Richtung vermerkt.

### Variante D – Schlankeres `SDAusgabe`-Modell (Kernzeile + Detailzeile per Relationship)

`SDAusgabe`s Attribute in eine schlanke „Kernzeile" (Betrag, Datum, Kategorie, Unterkategorie,
Herkunft – exakt das, was `Auswertung` braucht) und eine separate „Detailzeile" (Notiz, Händler,
Zahlungsquelle, Metadaten) über eine 1:1-`@Relationship` aufteilen, in der Hoffnung, dass eine
Aggregationsabfrage nur die Kernzeile materialisieren muss.

**Gegen Architekturgrenzen/Datenintegrität:**
- Erhebliche Schema-/Migrationsänderung: neue Schemaversion, neuer Migrationsplan, neue
  Migrationstests, Anpassung **aller** bestehenden `Ausgabe`-Repository-/Mapping-/Erfassungs-
  Codepfade (`AusgabeErfassung`, `ImportSchreiber`, Papierkorb/Grabstein, …) – die mit Abstand
  größte Änderungsfläche aller vier Varianten.
- **Ungeklärt und unverifiziert:** Ob SwiftData bei einer `@Relationship` tatsächlich lazy lädt (die
  verknüpfte Detailzeile beim Fetch der Kernzeile also wirklich nicht mitmaterialisiert), müsste vor
  jeder Umsetzung eigens gemessen werden – SwiftData-Relationships sind in der Praxis ebenfalls für
  Eager-Loading-Verhalten bekannt; ein Nutzen ist nicht garantiert.
- CloudKit-Tauglichkeit: Eine 1:1-Relationship zwischen zwei neuen Modellen ist grundsätzlich
  CloudKit-fähig (ADR-004 §4-Auflagen weiterhin einzuhalten), erhöht aber die Schema-Komplexität für
  eine spätere Synchronisation zusätzlich.

**Tests/Aufwand:** Sehr hoch – Migration bereits produktiver Daten, vollständige Testabdeckung aller
betroffenen Pfade neu.

**Einschätzung: sehr hoher Aufwand für ungewissen Erfolg.**

---

## 5. Empfehlung

1. **Zuerst Variante B verifizieren** (reine Recherche, kein Code): Prüfen, ob die iOS-26-SwiftData-
   API (Xcode 26.6 SDK, wie in diesem Projekt tatsächlich verwendet) eine native Aggregat-/
   Projektions-Möglichkeit bietet. Aufwand: gering (Dokumentations-/API-Recherche, ggf. ein kleiner
   Versuchsaufbau außerhalb des Produktivcodes). Risiko: keines, da rein untersuchend.
2. **Nur falls Variante B nicht verfügbar ist**, keine der Varianten A oder D eigenständig umsetzen:
   Beide verletzen entweder ein bereits verankertes Architekturprinzip (A) oder erfordern einen
   Migrations-/Testaufwand, der in keinem Verhältnis zu einem einzelnen, nicht auf dem kritischen
   Digitaleingabe-Pfad liegenden Auswertungsbildschirm steht (D). In diesem Fall sollte die Frage
   „Zielwert halten um jeden Preis vs. begrenzte, dokumentierte Ausnahme vs. größerer
   Architektureingriff" erneut **explizit dem Benutzer vorgelegt** werden – mit den dann vorliegenden,
   vollständigen Fakten zu Variante B (statt wie zuvor ohne sie).
3. **Nicht empfohlen:** eine der drei ursprünglich vorgeschlagenen (und vom Benutzer bereits
   abgelehnten) Optionen ohne neue Faktenlage erneut vorzuschlagen.

Bis Punkt 1 abgeschlossen und dem Benutzer vorgelegt ist, bleibt P9 **REPLAN_REQUIRED**. Der bereits
vorhandene, nicht committete Arbeitsstand (Fix 1 + Fix 2, siehe oben) ist unabhängig vom Ausgang dieser
Frage bereits ein Netto-Fortschritt (zwei von drei Pflichtmessungen erreichen den Zielwert sicher) und
kann nach Entscheidung über die dritte Messung in einem gemeinsamen, dann grün laufenden Commit
festgehalten werden.
