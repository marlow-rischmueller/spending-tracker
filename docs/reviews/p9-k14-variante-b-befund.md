# P9-Replan: Faktenklärung Variante B (native SwiftData-Attribut-Projektion)

- Status: Faktenklärung abgeschlossen, **zur Entscheidung vorgelegt**. Kein Produktivcode geändert,
  keine Änderung an der P9-Akzeptanzmatrix, kein Commit. Der uncommittete Arbeitsstand aus Fix 1/Fix 2
  (siehe `docs/reviews/p9-k14-replan.md`) bleibt unverändert liegen.
- Nachbesserung (vor Freigabe des Prototyps): Der ursprüngliche Prototyp-Testpunkt 4 in Abschnitt 6
  prüfte nur ein Prädikat auf `datum`, das zugleich Teil von `propertiesToFetch` war – das beantwortet
  die eigentlich riskante Frage aus Abschnitt 4.3 (Prädikat auf einem **nicht** projizierten Attribut)
  nicht. Ersetzt durch einen Test, der das reale kombinierte Prädikat aus
  `AusgabeRepository+SwiftDataSpeicher.swift` nachbildet: `geloeschtAm` (Papierkorb-Status, bewusst
  **nicht** projiziert) **und** `datum` (Zeitraum, projiziert) gemeinsam im `#Predicate`, mit Beweis
  der exakten Treffermenge.
- **Prototyp umgesetzt und gemessen (Abschnitt 8): Ergebnis ist negativ für Variante B, deckt aber eine
  zuvor falsch zugeordnete Kostenstelle auf.** Der in Abschnitt 1.4 des zugehörigen Replans
  (`p9-k14-replan.md`) berichtete Wert „~380 ms Fetch" war eine reine Subtraktionsannahme
  (Gesamtzeit minus Mapping-Zeit), nie direkt gemessen. Eine gezielte Nachmessung in Abschnitt 8 zeigt:
  Der reine `context.fetch(...)` braucht nur **~130 ms**, die eigentliche Ursache der restlichen Zeit
  ist die anschließende **In-Swift-Sortierung mit Tie-Break (`sortiereMitTieBreak`, ~230 ms)** – nicht
  die SwiftData-Objektmaterialisierung. `propertiesToFetch` adressiert damit von vornherein nicht den
  dominanten Kostenanteil und machte den reinen Fetch im Prototyp sogar **langsamer** (189 ms statt
  136 ms). Variante B gilt nach dieser Messung als **nicht tragfähig** für das Auswertungsaggregat.
  P9 bleibt REPLAN_REQUIRED; siehe Abschnitt 8/9 für die vollständige Auswertung und eine neu
  entdeckte, noch nicht bewertete fünfte Möglichkeit (Variante E).
- Bezug: `docs/reviews/p9-k14-replan.md` (APPROVED als Entscheidungsgrundlage), Abschnitt 4, Variante B.
- Auftrag: Klären, ob SwiftData im tatsächlich installierten SDK eine öffentliche
  Aggregations-/Projektions-API bietet, die das Jahres-Auswertungsaggregat ohne vollständige
  `@Model`-Materialisierung von ~4.884 Zeilen ermöglicht.

---

## 1. Untersuchungsmethode

Kein Testcode, keine Laufzeitmessung in diesem Schritt – ausschließlich statische Prüfung der
tatsächlich installierten SDK-Schnittstelle:

```
/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk/
  System/Library/Frameworks/SwiftData.framework/Versions/A/Modules/SwiftData.swiftmodule/
  arm64e-apple-macos.swiftinterface
```

- Xcode 26.6 (Build 17F113), zugehöriges SDK intern versioniert als macOS 26.5
  (`swift-module-flags: -target arm64e-apple-macos26.5 …`, `-user-module-version 135`).
- Gegengeprüft gegen die iOS-SDK-Variante
  (`.../iPhoneOS.sdk/.../SwiftData.swiftmodule/arm64e-apple-ios.swiftinterface`, das tatsächliche
  Zielplattform-SDK des App-Targets, ADR-001 iOS 26): **`FetchDescriptor`, `propertiesToFetch` und
  alle unten genannten Symbole sind zwischen macOS- und iOS-SDK identisch.**
- Diese `.swiftinterface`-Datei ist die von Apple ausgelieferte, öffentliche Modulschnittstelle
  (`-library-level api`) – sie enthält exakt die Symbole, die einer App tatsächlich zur Verfügung
  stehen, mit vollständigen `@available`-Annotationen. Sie ist damit eine verbindlichere Quelle als
  eine Erinnerung an Dokumentationsseiten.

## 2. Kernbefund 1 (bestätigt negativ): Keine Aggregations-/Gruppierungs-API

Eine Suche über die gesamte Schnittstelle (1.306 Zeilen) nach Aggregat-/Gruppierungs-Konzepten
(„aggregate“, „groupBy“/„group by“, „dictionaryResult“, „NSExpression“, „sum(“,
„propertiesToGroupBy“) liefert **keinen einzigen Treffer**. Es gibt kein zu CoreDatas
`NSFetchRequest.resultType = .dictionaryResultType` mit `propertiesToGroupBy`/`NSExpressionDescription`
vergleichbares Konzept in SwiftData – weder in der ursprünglichen (macOS 14/iOS 17) noch in der
aktuellen (macOS/iOS 26) Version. Auch die neue, iOS-26-exklusive `DataStoreFetchRequest`/
`DataStoreFetchResult`-Familie (Zeilen 99–101, 271–282) ist keine Aggregat-API, sondern die
Infrastruktur zum Implementieren **eigener** Backing-Stores (`DataStore`-Protokoll) – für den
produktiven `DefaultStore` (SQLite) intern verwendet, nicht für aggregierende Anwendungsabfragen
gedacht oder nutzbar.

**Damit ist die im Replan offen gelassene Frage „Aggregat-API vorhanden?“ mit Nein beantwortet.**

## 3. Kernbefund 2 (neu, korrigiert eine falsche Annahme des Replans): `FetchDescriptor.propertiesToFetch` existiert bereits seit macOS 14/iOS 17

```swift
@available(swift 5.9)
@available(macOS 14, iOS 17, tvOS 17, watchOS 10, *)
public struct FetchDescriptor<T> where T : SwiftData.PersistentModel {
  public var predicate: Foundation.Predicate<T>?
  public var sortBy: [Foundation.SortDescriptor<T>]
  public var fetchLimit: Swift.Int?
  public var fetchOffset: Swift.Int?
  public var includePendingChanges: Swift.Bool
  public var propertiesToFetch: [Swift.PartialKeyPath<T>]
  public var relationshipKeyPathsForPrefetching: [Swift.PartialKeyPath<T>]
  public init(predicate: Foundation.Predicate<T>? = nil, sortBy: [Foundation.SortDescriptor<T>] = [])
}
```

`propertiesToFetch`/`relationshipKeyPathsForPrefetching` tragen **keine eigene, spätere
`@available`-Annotation** – sie gelten seit der ursprünglichen Verfügbarkeit des gesamten Structs
(macOS 14/iOS 17), deutlich unterhalb der Plattformböden dieses Projekts (`AusgabenPersistenz`: iOS 18/
macOS 14; App-Target: iOS 26, ADR-001). Es handelt sich **nicht** um eine neue iOS-26-Fähigkeit,
sondern um eine von Anfang an vorhandene, in diesem Projekt bislang nicht genutzte Möglichkeit,
`FetchDescriptor` auf eine Teilmenge der Attribute zu beschränken (ein `[PartialKeyPath<T>]`, z. B.
`[\SDAusgabe.betragCent, \SDAusgabe.datum, \SDAusgabe.kategorieID, \SDAusgabe.unterkategorieID,
\SDAusgabe.herkunft]`).

**Korrektur gegenüber `p9-k14-replan.md` Abschnitt 4/Variante B:** Dort wurde spekuliert, „frühere
SwiftData-Versionen (iOS 17/18) boten das nicht“ – das ist nach dieser Prüfung **falsch**. Die
Projektions-Möglichkeit existierte bereits; sie wurde in der bisherigen Implementierung schlicht nicht
verwendet (`repository-vertraege.md`/`persistenz-schema.md` gingen fälschlich davon aus, SwiftData
biete „keine … Projektion auf eine Teilmenge der Attribute“).

## 4. Was `propertiesToFetch` tatsächlich verspricht – und was offen bleibt

**Dokumentierter Zweck** (Apples SwiftData-Referenz zu `FetchDescriptor.propertiesToFetch`, sinngemäß):
eine Liste von Attribut-Zeigern, auf die eine Abfrage die tatsächlich geladenen Werte beschränkt –
gedacht, um bei großen Modellen mit vielen oder großen Attributen (Bild-Blobs, lange Texte) nicht jede
Abfrage mit unnötigem Ladeaufwand zu belasten.

**Was aus der Schnittstellendatei allein nicht hervorgeht (keine Doc-Kommentare in einer
`.swiftinterface`, diese werden bei der Schnittstellengenerierung entfernt) und deshalb eine
empirische Prüfung braucht, bevor daraus eine belastbare K14-Erwartung wird:**

1. **Ob die Reduktion tatsächlich die dominante Kostenkomponente (Objekt-/Instanz-Erzeugung inkl.
   `Observable`-Beobachtungs-Infrastruktur je `@Model`-Zeile) senkt**, oder nur die von der Zeile
   gelesene Spaltenmenge (I/O) – bei `SDAusgabe` mit 15 skalaren Feldern (keine Blobs, keine langen
   Texte) ist unklar, wie groß der Anteil ist, den weniger gelesene Spalten an den gemessenen ~380 ms
   Fetch-Zeit ausmachen.
2. **Zugriffsverhalten auf nicht projizierte Eigenschaften.** Jedes `SDAusgabe`-Attribut hat einen
   CloudKit-tauglichen Vorgabewert (`= 0`, `= ""`, `nil`, ADR-004 §4). Unklar, ob der Zugriff auf ein
   nicht in `propertiesToFetch` enthaltenes Attribut (a) einen impliziten Nachlade-Fault auslöst, (b)
   stillschweigend den deklarierten Vorgabewert liefert, oder (c) einen Laufzeitfehler auslöst. Fall
   (b) wäre ein **Korrektheitsrisiko**, falls ein künftiger Aufrufer versehentlich ein nicht
   projiziertes Feld einer projizierten Zeile liest und einen plausibel aussehenden, aber falschen
   Vorgabewert statt eines Fehlers erhält.
3. **Zusammenspiel mit dem bestehenden `#Predicate`** (Papierkorb- und Zeitraum-Filter, K11/UC-09):
   Ob ein Prädikat weiterhin uneingeschränkt auf **beliebigen** Attributen filtern kann, auch wenn nur
   eine Teilmenge davon in `propertiesToFetch` materialisiert wird. Erwartung (analog CoreData) ist
   Ja, aber nicht durch die Schnittstellendatei belegt.

**Alle drei Punkte sind der Inhalt des unten vorgeschlagenen Prototyps – nicht Annahmen, auf denen
bereits eine Umsetzungsentscheidung beruhen sollte.**

## 5. Vereinbarkeit mit K11/UC-09 (ein einziger Filterpfad)

`propertiesToFetch` ändert **nur**, welche Spalten einer bereits durch das (unverändert einzige)
`#Predicate` gefilterten Zeilenmenge materialisiert werden – **nicht**, welche Zeilen zurückkommen.
Der Filterpfad selbst (`AusgabenFilter` → `#Predicate`) bliebe exakt derselbe wie heute, für Listen-
wie für Auswertungsabfragen. Es entstünde **kein** zweiter Filtermechanismus und **keine** doppelt zu
pflegende Filterlogik – anders als bei der in Variante A verworfenen rohen SQL-Abfrage. Die einzige
architektonische Ergänzung wäre eine **neue, additive** Repository-Methode ausschließlich für den
Auswertungsfall (z. B. `AusgabeRepository.aggregationswerte(_ filter: AusgabenFilter) -> [Auswertungszeile]`
mit einem schlanken, aggregationsspezifischen Rückgabetyp statt der vollständigen `Ausgabe`), die
intern denselben `#Predicate`-Aufbau wie `suchen(...)` wiederverwendet (kein Duplikat der
Filterbedingungen) und sich nur in `propertiesToFetch` sowie im schlankeren Rückgabetyp unterscheidet.
`suchen(...)` selbst bliebe für F-20/F-17 unverändert.

## 6. Nachtragsplan (zur Bestätigung, noch nicht umgesetzt)

**Ziel:** Belegen, ob `propertiesToFetch` die Fetch-/Materialisierungszeit der drei offenen Punkte aus
Abschnitt 4 tatsächlich senkt, bevor eine Matrixänderung beschlossen wird.

**Umfang des Prototyps (minimal, isoliert, kein Bestandteil der committeten Suite):**

1. Ein neuer `FetchDescriptor<SDAusgabe>` mit demselben Zeitraum-`#Predicate` wie heute, zusätzlich
   `propertiesToFetch = [\.betragCent, \.datum, \.kategorieID, \.unterkategorieID, \.herkunft]`.
2. Dieselbe Warm-up-+-Median-Messmethode wie in `AuswertungsPerformanceTests` (Abschnitt 7 der
   Akzeptanzmatrix), gegen denselben eingecheckten Referenzbestand, für dieselbe Jahresabfrage
   (~4.884 Treffer).
3. Ein gezielter Test, der auf einer projizierten Zeile ein **nicht** projiziertes Attribut (z. B.
   `notiz`) liest und das tatsächliche Verhalten dokumentiert (Fault, Vorgabewert oder Fehler) – klärt
   Punkt 4.2 empirisch statt spekulativ.
4. **Test mit einem Prädikat auf einem bewusst nicht projizierten Attribut (klärt Punkt 4.3 tatsächlich,
   ersetzt den ursprünglich unzureichenden Testpunkt).** Der reale Produktivcode
   (`AusgabeRepository+SwiftDataSpeicher.swift`) verknüpft, sobald ein Zeitraum gesetzt ist, immer
   `geloeschtAm` (Papierkorb-Status) **und** `datum` (Zeitraum) in einem gemeinsamen `#Predicate` –
   `Auswertung` braucht `geloeschtAm` selbst nicht, es bliebe also bewusst **außerhalb** von
   `propertiesToFetch`, während `datum` darin enthalten ist. Genau diese Konstellation (Prädikat auf
   einem nicht projizierten Feld, kombiniert mit einem projizierten) muss der Prototyp nachbilden,
   nicht ein Prädikat, das ausschließlich auf bereits projizierten Feldern arbeitet.
   - Eigener, kleiner Testdatensatz (nicht der 25.000er-Referenzbestand – der enthält keine
     Papierkorb-Einträge, siehe `ReferenzbestandGenerator`, und könnte diesen Fall deshalb gar nicht
     zeigen): eine bewusste Mischung aktiver und in den Papierkorb verschobener Ausgaben
     (`geloeschtAm` gesetzt/`nil`) innerhalb **desselben** Zeitraums, plus mindestens eine aktive und
     eine gelöschte Ausgabe **außerhalb** des Zeitraums (Grenzfallabdeckung).
   - Abfrage mit `predicate: geloeschtAm == nil && datum >= start && datum <= ende` und
     `propertiesToFetch = [\.betragCent, \.datum, \.kategorieID, \.unterkategorieID, \.herkunft]`
     (ohne `\.geloeschtAm`).
   - **Beweispflicht:** Die zurückgelieferte ID-Menge entspricht exakt der erwarteten Teilmenge (aktiv
     **und** im Zeitraum, weder gelöschte noch außerhalb liegende Zeilen) – und ist identisch mit dem
     Ergebnis derselben Abfrage **ohne** `propertiesToFetch` (Kontrollabfrage auf denselben Daten).
     Erst dieser Doppelbeweis (richtige Treffermenge + Übereinstimmung mit der ungekürzten Referenz)
     belegt, dass `propertiesToFetch` die Prädikatauswertung auf nicht projizierten Attributen nicht
     beeinträchtigt.

**Erwartete K14-Messung (Hypothese, durch den Prototyp zu bestätigen oder zu widerlegen):** Eine
spürbare, aber nicht notwendigerweise auf < 250 ms ausreichende Senkung der Fetch-Zeit, da `SDAusgabe`
ausschließlich skalare Felder ohne große Blobs trägt und ein Teil der ~380 ms vermutlich auf die reine
Objekt-/Beobachtungs-Infrastruktur pro `@Model`-Instanz entfällt, die `propertiesToFetch` laut
Abschnitt 4.1 möglicherweise nicht reduziert. **Diese Erwartung ist ausdrücklich unsicher** – exakt
deshalb der Prototyp vor jeder Matrixentscheidung.

**Falls der Prototyp den Zielwert erreicht oder deutlich annähert:** Nachtrag zur Akzeptanzmatrix mit
der neuen Repository-Methode (additiv, siehe Abschnitt 5), Vertragstests in `SpeicherFake` **und**
`SwiftDataSpeicher` (beide Repository-Implementierungen müssen die neue Methode tragen, analog jeder
bisherigen Repository-Erweiterung in diesem Projekt), aktualisierte `AuswertungsPerformanceTests`.

**Falls nicht:** Variante B entfällt ebenfalls; es verbleiben nur Variante A (verworfen, verletzt
K11/UC-09-Prinzip) und Variante D (sehr hoher Migrationsaufwand) aus dem ursprünglichen Replan – dann
erneut dem Benutzer zur Lenkung vorzulegen, wie in `p9-k14-replan.md` Abschnitt 5, Punkt 2 vorgesehen.

**Aufwandsschätzung für den Prototyp selbst:** klein – ein neuer, isolierter Testfall in
`AusgabenPersistenzTests` gegen den bereits vorhandenen Fixture-Store, keine Schema-, Migrations- oder
Repository-Vertragsänderung. Kein Risiko für bestehenden Code, da rein lesend und additiv.

## 7. Empfehlung

Den in Abschnitt 6 beschriebenen Prototyp bauen und messen, **bevor** eine Entscheidung über die
K14-Matrixanpassung getroffen wird. Das ist mit deutlich geringerem Aufwand und Risiko möglich als
Variante A oder D und bewegt sich vollständig innerhalb bereits offiziell dokumentierter, seit
macOS 14/iOS 17 stabiler SwiftData-API – kein Roh-SQL-Umweg, keine Schema-Migration, kein zweiter
Filterpfad. Ob das Ergebnis den K14-Zielwert tatsächlich erreicht, bleibt trotzdem offen, bis
gemessen wurde (Abschnitt 4).

Bis zur Bestätigung, den Prototyp zu bauen, bleibt P9 **REPLAN_REQUIRED**.

---

## 8. Ergebnis des Prototyps (umgesetzt und gemessen)

**Umsetzung:** Isolierter Testfall `Tests/AusgabenPersistenzTests/ZZPrototypVarianteB.swift` – eigener
`ModelContext` direkt aus `AusgabenModelContainer.erzeugeAnURL(...)`/`erzeugeInMemory()`, ausschließlich
eigene `FetchDescriptor`-Aufrufe. Berührt `SwiftDataSpeicher`/`AusgabeRepository` nicht, keine
Repository-Vertragsänderung, nicht committet. Dieselbe Warm-up-+-fünf-Läufe-+-Median-Messmethode wie
in `AuswertungsPerformanceTests`.

### 8.1 Verhaltensnachweis 1: Zugriff auf ein nicht projiziertes Attribut (Frage aus Abschnitt 4.2)

Fünf Zeilen aus dem 25.000-Referenzbestand projiziert gelesen (`propertiesToFetch` ohne `notiz`/
`waehrungscode`), anschließend `notiz`/`waehrungscode` auf den projizierten Objekten gelesen und gegen
eine vollständige Kontrollabfrage derselben Zeilen verglichen.

**Ergebnis: eindeutig und positiv.** Der Zugriff auf ein nicht projiziertes Attribut liefert den
tatsächlich gespeicherten Wert (SwiftData lädt transparent nach), **nicht** den deklarierten
CloudKit-Vorgabewert und keinen Fehler:

```
PROTOTYP notiz(id: D177FADB-…) projiziert-gelesen=Optional("Notiz 3412") referenz=Optional("Notiz 3412")
```

Alle fünf Zeilen (vier mit `notiz == nil`, eine mit echtem Text) stimmten exakt mit der Kontrollabfrage
überein. **Das in Abschnitt 4.2 befürchtete Korrektheitsrisiko (stiller Vorgabewert statt Fehler)
besteht nicht** – wäre aber ohnehin nur relevant gewesen, wenn Variante B tatsächlich umgesetzt würde.

### 8.2 Verhaltensnachweis 2: Prädikat auf einem bewusst nicht projizierten Attribut (Frage aus Abschnitt 4.3, korrigierter Test)

Eigener Testbestand (vier Zeilen, alle vier Kombinationen aus aktiv/gelöscht × im Zeitraum/außerhalb).
Abfrage mit `geloeschtAm == nil && datum >= start && datum <= ende`, `geloeschtAm` bewusst **nicht** in
`propertiesToFetch`, `datum` darin enthalten.

**Ergebnis: eindeutig und positiv.**

```
PROTOTYP erwartet=[C1] kontrolle=[C1] projiziert=[C1]
```

Erwartete Treffermenge, Kontrollabfrage ohne `propertiesToFetch` und Prototyp-Abfrage mit
`propertiesToFetch` liefern identisch **nur** die aktive, im Zeitraum liegende Zeile. Ein Prädikat auf
einem nicht projizierten Attribut wird also korrekt und vollständig ausgewertet – **kein**
Korrektheitsrisiko in der von Punkt 3 des Nachbesserungsauftrags verlangten, realitätsnahen
Konstellation.

### 8.3 Leistungsmessung: unerwartetes und entscheidendes Ergebnis

Messung gegen den 25.000-Referenzbestand, Jahreszeitraum 2029 (~4.884 Treffer), Warm-up + 5 Läufe,
Median:

| Messung | Median | Minimum | Maximum |
|---|---|---|---|
| Reiner Fetch **ohne** `propertiesToFetch` | 136,6 ms | 135,5 ms | 139,0 ms |
| Reiner Fetch **mit** `propertiesToFetch` | 189,4 ms | 187,4 ms | 207,1 ms |
| Ende-zu-Ende **mit** `propertiesToFetch` (Fetch + schlanke Aggregation direkt auf den projizierten Feldern, ohne `Ausgabe`-Domänentyp) | 212,0 ms | 206,2 ms | 212,9 ms |

**`propertiesToFetch` macht den reinen Fetch in diesem Prototyp nicht schneller, sondern ~40 % 
langsamer** (189 ms statt 137 ms) – vermutlich, weil `SDAusgabe` ausschließlich kleine Skalarfelder
ohne Blobs trägt (Abschnitt 4.1 vermutete das bereits als Möglichkeit) und der zusätzliche
Verwaltungsaufwand für die Projektion selbst den (hier ohnehin geringen) Ersparnisanteil übersteigt.

**Wichtiger als das Für-sich-Ergebnis: Ein direkter Vergleich mit der bisherigen Annahme aus dem
Replan deckt eine falsche Kostenzuordnung auf.** `p9-k14-replan.md` Abschnitt 1.4 bezifferte den reinen
Fetch-Anteil der Produktivmessung mit „~380–385 ms" – abgeleitet allein durch Subtraktion
(Gesamtzeit 443 ms minus Mapping-Zeit ~58 ms), nie direkt gemessen. Eine gezielte Nachmessung direkt im
Produktivpfad (`AusgabeRepository+SwiftDataSpeicher.swift`, temporär instrumentiert, sofort wieder
entfernt, kein Commit) ergibt die tatsächliche Aufteilung:

| Teilschritt (Produktivpfad, Jahresabfrage, ~4.884 Treffer) | Median über 6 Beobachtungen |
|---|---|
| `context.fetch(...)` (Zeitraum-Prädikat) | **~130 ms** |
| `sortiereMitTieBreak(...)` (In-Swift-Sortierung mit UUID-Tie-Break) | **~230 ms** |
| `domaene([SDAusgabe]) -> [Ausgabe]` (Mapping) | ~57 ms |
| **Summe** | ~417 ms (Restdifferenz zu den 443–478 ms der Suite: Messrauschen + Aggregation) |

**Die dominante, bislang falsch zugeordnete Kostenstelle ist die In-Swift-Sortierung, nicht der
SwiftData-Fetch.** Der reine Fetch-Wert (~130 ms) deckt sich exakt mit dem unabhängig im isolierten
Prototyp gemessenen Wert (136,6 ms) – die beiden Messungen bestätigen sich gegenseitig und schließen
Mess-Artefakte als Erklärung aus.

## 9. Korrigierte Gesamteinschätzung

1. **Variante B (`propertiesToFetch`) ist nach dieser Messung nicht tragfähig für das
   Auswertungsaggregat** – sowohl weil sie im Prototyp keine Verbesserung, sondern eine Verschlechterung
   des Fetch-Anteils zeigte, als auch weil der Fetch-Anteil ohnehin nie die dominante Kostenstelle war.
   Die Verhaltensnachweise (Abschnitt 8.1/8.2) bleiben zwar positiv (keine Korrektheitsrisiken bei
   Fault-Verhalten oder Prädikatauswertung), das ist aber gegenstandslos, wenn die Leistungsmessung
   selbst negativ ausfällt.
2. **Neuer, in den vier ursprünglichen Varianten nicht enthaltener Befund: Die Sortierung mit
   UUID-Tie-Break (`sortiereMitTieBreak`) ist die eigentliche dominante Kostenstelle (~230 von ~417–478
   ms).** Naheliegende Erklärung (nicht in diesem Schritt weiter geprüft, da außerhalb des genehmigten
   Prototyp-Rahmens): `SDAusgabe`-Eigenschaften sind `@Model`-Attribute mit eigener
   Beobachtungs-/Backing-Store-Indirektion statt einfacher gespeicherter Felder; ein wiederholter
   Zugriff auf `.datum`/`.id` während ~58.000 Sortiervergleichen (4.884 · log₂(4.884)) könnte je Zugriff
   einen nicht vernachlässigbaren Overhead tragen. Eine mögliche, bislang nicht bewertete **Variante E**
   wäre, die Sortierschlüssel (`datum`, `id.uuidString`) einmalig in ein Array reiner Werttypen zu
   extrahieren und **das** zu sortieren, statt wiederholt auf den `@Model`-Objekten selbst zu
   vergleichen – deutlich kleinerer Eingriff als jede der Varianten A/B/D, ausschließlich innerhalb der
   bestehenden `AusgabeRepository+SwiftDataSpeicher.swift`, keine Schema-/Vertragsänderung. **Nicht
   geprüft, nicht empfohlen, nicht umgesetzt** – lediglich als Beobachtung aus dieser Messung
   festgehalten, da die Freigabe für diesen Schritt ausdrücklich nur den Variante-B-Prototyp umfasste.
3. **P9 bleibt REPLAN_REQUIRED.** Von den ursprünglich vier Varianten sind B (nicht tragfähig, jetzt
   belegt), C (vom Benutzer bereits ausgeschlossen) übrig entfallen; A (verletzt K11/UC-09) und D (sehr
   hoher Migrationsaufwand) bleiben unverändert nicht empfohlen. Hinzugekommen ist die unbewertete
   Variante E (Sortier-Vorextraktion), die aufgrund der jetzt vorliegenden Kostenaufschlüsselung
   erfolgversprechender wirkt als jede der vier ursprünglichen Varianten, aber eine eigene, noch nicht
   durchgeführte Prüfung (Korrektheit des Tie-Break-Verhaltens, Messung) bräuchte, bevor sie ernsthaft
   zur Wahl steht.

**Zur Lenkung:** Soll Variante E (Sortier-Vorextraktion) als nächster, ähnlich eng begrenzter
Prototyp-Schritt untersucht werden – mit dem gleichen Vorgehen wie hier (isoliert, kein Commit, Beweis
der Sortierkorrektheit inklusive Tie-Break und Messung vor jeder Integrationsentscheidung)?

