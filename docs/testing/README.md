# Teststrategie

## Übersicht

Die Teststrategie für die Ausgaben-Tracking-App umfasst mehrere Ebenen. In Paket P0 existiert nur die Infrastruktur. Tests für Fachlogik entstehen mit den ersten Implementierungen in P1.

## Testebenen

### Ebene 1: Unit-Tests der Fachlogik (Swift Testing im Paket)

**Wo:** `Tests/AusgabenDomainTests/`  
**Framework:** Swift Testing (`import Testing`)  
**Abhängigkeit:** `AusgabenDomain`  
**Plattform:** macOS, kein Simulator erforderlich  
**Ausführung:** `swift test`  
**Geschwindigkeit:** Sekunden bis wenige Sekunden pro Suite

In dieser Ebene laufen Tests für:
- Wertetypen nach ADR-006: `Geldbetrag` (ganzzahlige Cent), `Kalendertag` (lokales Datum ohne Uhrzeit)
- Geschäftslogik: Filterung, Summation, Wiederholungsregeln
- Grenzfälle: Monatsenden, Schaltjahre, Jahreswechsel, Betragsgrenzen

**Determinismus:** Tests nutzen eine injizierte `Uhr` (ADR-006) statt `Date()`. Die Uhr wird in Tests auf feste Werte gesetzt (z.B. 2026-08-12), damit Schaltjahrtests und Monatsende-Szenarien reproduzierbar sind.

### Ebene 2: Persistenz- und Integrationstests (Swift Testing im Paket, seit P3)

**Wo:** Target `AusgabenPersistenzTests` in `Tests/`  
**Framework:** Swift Testing  
**Abhängigkeiten:** `AusgabenPersistenz`, `AusgabenDomain`  
**Plattform:** macOS, In-Memory-Container für Persistenztests, echter Fixture-Store für
Migrationstests (ADR-003)  
**Ausführung:** `swift test --no-parallel` (siehe „Bekannte Einschränkung" unten)

Diese Ebene testet die SwiftData-Umsetzung der Repository-Protokolle aus `AusgabenDomain`
(`SwiftDataSpeicher`, Details in `docs/architecture/persistenz-schema.md`):

| Datei | Suite | Schwerpunkt |
|---|---|---|
| `KategorieRepositoryPersistenzTests.swift` | „KategorieRepository – Persistenz" | Revisionsvergabe, `alle(einschliesslichArchivierter:)`, `loeschen` gegen unreferenzierte/durch Ausgabe/durch Unterkategorie referenzierte Kategorien. |
| `UnterkategorieRepositoryPersistenzTests.swift` | „UnterkategorieRepository – Persistenz" | Doppelter Name innerhalb derselben Elternkategorie abgelehnt, derselbe Name unter verschiedenen Elternkategorien und erneutes Speichern derselben Unterkategorie erlaubt, `fuerKategorie` sortiert und archivierungsgefiltert, `loeschen` gegen Referenz. |
| `HaendlerRepositoryPersistenzTests.swift` | „HaendlerRepository – Persistenz" | `vorschlaege` unabhängig von Groß-/Kleinschreibung und Diakritika, blendet archivierte aus, leeres Ergebnis ohne Treffer; `alle` sortiert/filtert; `loeschen` gegen Referenz. |
| `ZahlungsquelleRepositoryPersistenzTests.swift` | „ZahlungsquelleRepository – Persistenz" | `alle` filtert archivierte aus, `loeschen` unreferenziert/referenziert. |
| `AusgabeRepositoryPersistenzTests.swift` | „AusgabeRepository – Persistenz" | Revisionsvergabe; `suchen` filtert nach Zeitraum, Kategorie, Unterkategorie, Händler, Zahlungsquelle, Herkunft; Volltextsuche über Notiz **und** referenzierten Händlernamen; Papierkorb-Filter; alle vier Sortierungen inklusive stabilem Gleichstand-Tie-Break über `id.uuidString`; `limit`-Vertrag (negativ wirft, `0` liefert leer, Stabilität über wiederholte Aufrufe bei Gleichständen). |
| `InstallationszustandSpeicherPersistenzTests.swift` | „InstallationszustandSpeicher – Persistenz" | Erste Ausführung erzeugt neuen Zustand, `schreiben` persistiert vollständig, Zähler steigt bei aufeinanderfolgenden lokalen Änderungen monoton. |
| `AtomaritaetTests.swift` | „Atomarität von Entität und Installationszustand" | Ein abgelehnter doppelter Unterkategorie-Name bzw. eine abgelehnte referenzierte Löschung lässt `lokalerZaehler` nachweislich unverändert (der einzige beobachtbare Weg, die geforderte Ein-Transaktion-Zusicherung ohne einen erzwungenen `ModelContext`-Absturz zu prüfen); jeder erfolgreiche Schreibvorgang hebt den Zähler auf mindestens die vergebene Revision. |
| `MigrationTests.swift` | „Migration SchemaV1 -> SchemaV2" | Öffnet eine Kopie des eingecheckten `SchemaV1`-Fixture-Stores mit dem produktiven Migrationsplan und prüft **Datenwerte** (nicht nur, dass der Store sich öffnet): Installationszustand unverändert, Stammdaten-Werte erhalten, leere Notiz auf `nil` normalisiert, nicht leere Notiz unverändert, Papierkorb-Markierung erhalten, Suche nach der Migration filtert korrekt. |
| `DurabilitaetUndNebenlaeufigkeitTests.swift` | „Haltbarkeit und Nebenläufigkeit" | Zwei Prüfungen, die die übrigen In-Memory-Tests strukturell nicht abdecken können: Entität und `lokalerZaehler` überstehen das Schließen und erneute Öffnen eines dateibasierten Stores (`erzeugeAnURL(_:)`); 25 gleichzeitige `speichern(...)`-Aufrufe auf **einen** `SwiftDataSpeicher` (`withThrowingTaskGroup`) vergeben lückenlos eindeutige Revisionen `1...N` und `lokalerZaehler == N`. |
| `TransaktionsFehlerinjektionTests.swift` | „Transaktionsfehler: Fehlerinjektion und Erstschreibfall" | Nutzt die `@testable`-Fehlerinjektion `SwiftDataSpeicher.naechsterTestFehlerBeimSpeichern`, um einen echten `save()`-Fehlschlag (nicht nur eine fachliche Ablehnung) für Neuanlage, Aktualisierung und Löschung zu erzwingen und den Rollback-Pfad direkt zu prüfen – jeweils zusätzlich über einen **frischen** `SwiftDataSpeicher` gegen denselben `ModelContainer`, der ausschließlich tatsächlich persistierte Daten sieht, nicht nur den Context, der den Fehlschlag verursacht hat; belegt außerdem über `anzahlSpeichernAufrufe`, dass der allererste Schreibvorgang einer frischen Installation Entität und neu angelegte Installationszustand-Zeile in genau einem `save()` sichert, während ein alleinstehendes erstes `lesen()` innerhalb desselben Kontexts ebenfalls sofort speichert – und über einen dateibasierten Container mit unabhängigem Neuöffnen zusätzlich belegt, dass die dabei neu erzeugte `geraeteID` einen echten Neustart übersteht. |
| `AusgabeMappingFehlerTests.swift` | „AusgabeMapping – Fehlerpfade bei beschädigten Zeilen" | Deckt `AusgabeMappingFehler.unbekannteHerkunft`/`.unbekannteWaehrung` ab (über keinen regulären Schreibpfad erreichbar), über direkt konstruierte `SDAusgabe`-Rohzeilen mit `@testable import`. |

**Bekannte Einschränkung:** Gleichzeitig als Swift-Testing-Tasks laufende Testfunktionen, die je
einen eigenen In-Memory-`ModelContainer` anlegen, lösen vereinzelt einen SwiftData-Absturz
(Signal 11) aus. `--no-parallel` umgeht das zuverlässig (über mehrere Wiederholungen verifiziert)
und betrifft nur die Testausführung, nicht die Produktivarchitektur (ein Container je Installation).
Details in `docs/architecture/persistenz-schema.md`.

### Ebene 3: UI-Tests (XCUITest im App-Projekt, seit P2)

**Wo:** Target `AusgabenUITests` im Xcode-Projekt `Ausgaben.xcodeproj`\
**Framework:** XCUITest  
**Plattform:** iOS-26-Simulator  
**Ausführung:** `xcodebuild test -project Ausgaben.xcodeproj -scheme Ausgaben`, manuell bzw. zur Abnahme – nicht Teil von `scripts/pruefen.sh`\
**Geschwindigkeit:** Sekunden bis wenige Minuten pro Testlauf

Mit P2 entstehen die ersten echten Tests dieser Ebene – Navigation, nicht End-to-End-Workflows mit
Fachdaten, da es die noch nicht gibt:
- Alle fünf Bereiche aus F-24 sind über die Tableiste erreichbar.
- Der Standardbereich auf dem iPhone ist „Erfassung".
- Der Wechsel zwischen Bereichen zeigt den erwarteten Bereichsinhalt.
- Startperformance (`XCTApplicationLaunchMetric`).

Spätere Pakete ergänzen echte End-to-End-Workflows (Ausgabe erfassen → speichern → in der Liste
sehen, Formularvalidierung, Zustandswechsel), sobald die zugehörige Fachlogik existiert.

### Ebene 4: Abnahmetests (P11, manuell auf echtem Gerät)

**Plattform:** iPhone mit iOS 26  
**Umfang:** Realistische Szenarien über mehrere Tage oder Wochen
**Fokus:** Stabilität, Datenintegrität, Bedienbarkeit

## Swift Testing nutzen

Das Testing-Framework in `AusgabenDomainTests` ist **Swift Testing** (seit Swift 6.0), nicht XCTest.

### Syntax

Der Import erfolgt regulär (`import AusgabenDomain`), da Tests die öffentliche Schnittstelle prüfen. `@testable import` kommt nur dort zum Einsatz, wo interne, nicht-öffentliche Details geprüft werden müssen.

```swift
import AusgabenDomain
import Testing

@Suite("Name der Testsuite")
struct MeineTests {
    @Test("Beschreibung des Tests")
    func testEtwas() {
        // Arrange
        let eingabe = ...

        // Act
        let ergebnis = ...

        // Assert
        #expect(ergebnis == erwartet, "Deutsche Beschreibung bei Fehler")
    }
}
```

### Wichtig: Force-Unwrap vermeiden

In der `.swift-format`-Konfiguration sind `NeverForceUnwrap` und `NeverUseForceTry` aktiviert (true). Das bedeutet:

- `let x = optional!` ist nicht erlaubt.
- `try! function()` ist nicht erlaubt.

**In Tests:** `try #require(...)` aus Swift Testing dient als Ersatz. `#require` liefert den entpackten Wert direkt zurück; die Testfunktion muss dafür `throws` deklariert sein.

```swift
// Falsch:
let optional: Int? = maybeValue()
let unwrapped = optional!  // Fehler: Force-Unwrap verboten

// Richtig:
@Test("Beschreibung des Tests")
func testEtwas() throws {
    let optional: Int? = maybeValue()
    let wert = try #require(optional)  // wert ist Int, nicht Int?
    // ...
}
```

Dies erzwingt eine Fehlerbehandlung anstelle versteckter Assertions.

## Reproduzierbarkeit und Determinismus

Anforderung (ADR-006): Tests dürfen nicht von der aktuellen Uhrzeit, dem Wochentag oder der Timezone abhängen.

**Falsch:**
```swift
func nextMonth() -> Kalendertag {
    let today = Date()  // ❌ Hängt vom Ausführungstag ab
    // ...
}
```

**Richtig:**
```swift
protocol Uhr {
    func heute() -> Kalendertag
}

func nextMonth(uhr: Uhr) -> Kalendertag {
    let today = uhr.heute()  // ✓ Testbar mit festen Werten
    // ...
}

// Im Test:
struct TestUhr: Uhr {
    func heute() -> Kalendertag {
        Kalendertag(2026, 8, 12)  // Festes Referenzdatum
    }
}
```

**Zu testende Grenzfälle:**
- Schaltjahre: 2024 (Schaltjahr), 2026 (normales Jahr)
- Monatsende mit Anker > 28: 31. März, dann April (hat nur 30 Tage)
- Jahresende: Dezember → Januar

## Testgruppen in P1a (Geld- und Kalenderkern)

Mit Paket P1a entstehen die ersten fachlichen Tests unter `Tests/AusgabenDomainTests/Basistypen/`,
alle als `@Suite` je Basistyp:

| Datei | Suite | Schwerpunkt |
|---|---|---|
| `GeldbetragTests.swift` | „Geldbetrag" | Wertebereich (1 bis 9.999.999.999 Cent), 0/negativ ungültig, Additions-/Subtraktionsüberlauf, deutsches Euroformat (`1.234,56 €`), Eingabeauswertung gültiger und ungültiger deutscher Zahleneingaben. |
| `KalendertagTests.swift` | „Kalendertag" + „Zeitzonenunabhängigkeit" (verschachtelt) | Validierung (Monat/Tag-Bereich, Schaltjahr), Vergleich, Schaltjahresregel, Tage-/Wochenarithmetik, Tagesdifferenz, Grenzübergang zu `Date` (UTC-Mitternacht), Zeitzonenunabhängigkeit unter Europe/Berlin, Pacific/Kiritimati (UTC+14) und Pacific/Midway (UTC−11), Sommerzeitgrenzen Europe/Berlin 2026 (Frühjahr 29.03., Herbst 25.10.), `wochentag()` (ISO 8601) gegen unabhängig mit `date +%u` ermittelte Referenzdaten (u. a. 1.1.1970 Donnerstag, 1.1.2000 Samstag) sowie ein zyklischer Sieben-Tage-Durchlauf. |
| `KalendertagAnkerTests.swift` | „Kalendertag – Monats- und Jahresanker" | Monatsanker 29/30/31 über 24 Folgemonate (2024 Schaltjahr, 2025 Nichtschaltjahr), expliziter Nachweis 31.01.→28.02.→31.03., Jahresanker 29.02. über mehrere Jahre. |
| `KalenderzeitraumTests.swift` | „Kalenderzeitraum" | Start/Ende-Validierung, `tageAnzahl()`, `enthaelt(_:)`. |
| `AuswertungszeitraumTests.swift` | „Auswertungszeitraum" | Auflösung aller sieben F-18-Zeitraumarten sowie die Vorperiodenregel K11: Februar/März gegen den jeweiligen Vormonat (unterschiedliche Tagesanzahl), Kalenderjahr, Year-to-date einschließlich Stichtag 29.02. eines Schaltjahres, letzte 365 Tage (auch über einen Jahreswechsel), benutzerdefiniert (auch über einen Jahreswechsel), Ablehnung eines benutzerdefinierten Zeitraums über einem Jahr. |
| `WiederholungsintervallTests.swift` | „Wiederholungsintervall" | Validierung von `Terminanker` je Einheit (Wochentag 1...7, Tag-im-Monat 1...31, Monat-und-Tag 1...12/1...31), Schrittweiten für Tage/Wochen/Monate/Jahre mit den Vielfachen 1/2/3/12, „vierteljährlich" als Monate×3, erster Termin auf oder nach einem Stichtag nach ADR-005 §4.3.1 (inklusive des Falls, dass der Stichtag selbst ein Termin ist), Wochentag-Anker in `ersterTermin` (Stichtag trifft Anker, Anker weicht ab, kein Anker gesetzt), Jahresanker mit `Terminanker.monatUndTag`: Ankermonat bleibt unabhängig vom Stichtagsmonat erhalten, sowohl beim Jahressprung als auch wenn der Ankermonat noch vor dem Stichtag im selben Jahr liegt. |
| `UhrUndKalenderProviderTests.swift` | „Uhr und KalenderProvider" | `TestUhr` liefert ein festes Datum, `SystemKalenderProvider` verwendet die injizierte statt der globalen Zeitzone, `SystemUhr` liefert ein plausibles, mit einer unabhängig berechneten Referenz übereinstimmendes Datum. |

Alle Zeitangaben in diesen Tests sind entweder feste Kalendertage (`TestUhr`/direkte
`Kalendertag`-Konstruktion) oder – bei `SystemUhr` – als Plausibilitätsprüfung gegen eine im Test
selbst unabhängig berechnete Referenz formuliert; kein Test hängt vom tatsächlichen Ausführungstag
ab.

## Testgruppen in P1b (Entitäten)

Mit Paket P1b entstehen die ersten Entitäten-Tests unter `Tests/AusgabenDomainTests/Entitaeten/`,
ebenfalls als `@Suite` je Typ, plus eine gemeinsame Hilfsdatei `Testhilfen.swift` für eine
Standard-`EntitaetsMetadaten`-Instanz (vermeidet, alle vier Felder in jedem Testfall neu aufzubauen).

| Datei | Suite | Schwerpunkt |
|---|---|---|
| `EntitaetsMetadatenTests.swift` | „EntitaetsMetadaten" | Invariante `erstelltAm <= geaendertAm`, `aktualisiert(...)`, Codable-Roundtrip, Ablehnung eines manipulierten Datensatzes. |
| `AusgabeTests.swift` | „Ausgabe" | Zukunftsprüfung bei Neuanlage (Datum gleich/vor/nach „heute"), deren ausdrückliches Fehlen beim Decodieren von Bestandsdaten (K10), unabhängige Optionalität aller Detailfelder, Herkunft manuell/wiederkehrend, Papierkorb-Markierung, Codable-Roundtrip. |
| `KategorieTests.swift` | „Kategorie" | Leerer Name, archivierte Systemkategorie sowohl bei Erzeugung als auch über `archivieren()` abgelehnt, Systemkategorie bleibt umbenennbar, Codable-Roundtrip und Ablehnung eines manipulierten (archivierten) Systemkategorie-Datensatzes. |
| `UnterkategorieTests.swift` | „Unterkategorie" | Leerer Name, Archivieren/Entarchivieren, Codable-Roundtrip. |
| `HaendlerTests.swift` | „Haendler" | Leerer Name, Archivieren/Entarchivieren, Normalisierung des Suchwerts (Groß-/Kleinschreibung, Diakritika, Leerraum) ohne Rückwirkung auf den Anzeigenamen, Codable-Roundtrip. |
| `ZahlungsquelleTests.swift` | „Zahlungsquelle" | Leerer Name, Archivieren/Entarchivieren, Codable-Roundtrip. |

Die Testfälle „Codable lehnt ... ab" bauen den fachlich ungültigen Rohdatensatz über eine lokale, zur
Kodierungsform spiegelbildliche `Encodable`-Hilfsstruktur, statt handgeschriebenes JSON zu pflegen.

## Bekannte Einschränkungen in P1b

- **Keine Repository-Protokolle:** Referentielle Prüfungen (z. B. Eindeutigkeit eines
  Unterkategorie-Namens innerhalb der Elternkategorie, Löschbarkeit nur ohne Verweise) brauchen einen
  Bestand über mehrere Datensätze hinweg und sind daher nicht Teil dieser Ebene. Seit dem Vorpaket zu
  P3 existieren die Protokolle und ihre Vertragstests (siehe oben); die reale Persistenz dieser
  Prüfungen gegen SwiftData ist seit P3 in Ebene 2 (`AusgabenPersistenzTests`) abgedeckt.
- **Noch keine Wiederholungslogik:** Serien, Regelversionen, Vorkommnisse und die zugehörige
  Erzeugungslogik (ADR-005) entstehen erst in P7.

## Testgruppen im Vorpaket zu P3 (Repository-Protokolle)

Mit dem Vorpaket zu P3 entstehen unter `Tests/AusgabenDomainTests/Repositories/` sowohl reine
Logik-Tests als auch **Vertragstests**, die die neuen Repository-Protokolle aus
`Sources/AusgabenDomain/Repositories/` gegen einen In-Memory-Test-Doppelgänger
(`Testhilfen/SpeicherFake.swift`, ein `actor`, **keine Produktivimplementierung**) ausführen. Diese
Ebene bleibt Teil von `AusgabenDomainTests` (kein neues Target) – sie prüft Protokoll und
Vergaberegel, nicht SwiftData; Persistenz-/Integrationstests gegen die echte SwiftData-Umsetzung
sind seit P3 in Ebene 2 oben (`AusgabenPersistenzTests`) abgedeckt.

| Datei | Suite | Schwerpunkt |
|---|---|---|
| `AenderungskennungsvergabeTests.swift` | „Aenderungskennungsvergabe" | Reine Umsetzung von ADR-009 §4.3: erste Vergabe, fortlaufende lokale Änderungen, eine zuvor empfangene höhere Revision wird überschritten, `metadatenFuerSchreiben` erhält `erstelltAm` bei Aktualisierung/setzt es bei Neuanlage, Ablehnung von `heute` vor bestehendem `erstelltAm`, `geraeteID` der Kennung entspricht der Installation. |
| `AusgabenSucheTests.swift` | „AusgabenSuche" | Reine Umsetzung des `limit`-Vertrags aus `AusgabeRepository.suchen(...)`: `nil` und `0` sind gültig und bleiben unverändert, ein negativer Wert wirft `AusgabenSuchfehler.ungueltigesLimit` mit dem übergebenen Wert. |
| `KategorieRepositoryVertragsTests.swift` | „KategorieRepository – Vertrag" | Neuanlage/Aktualisierung vergibt Revision und erhält `erstelltAm`, `alle(einschliesslichArchivierter:)` blendet archivierte Kategorien aus, `loeschen` entfernt unreferenzierte und lehnt durch Ausgabe **oder** Unterkategorie referenzierte Kategorien ab (`StammdatenLoeschFehler.nochReferenziert`). |
| `UnterkategorieRepositoryVertragsTests.swift` | „UnterkategorieRepository – Vertrag" | `fuerKategorie` liefert nur eigene Unterkategorien, doppelter Name innerhalb derselben Elternkategorie wird abgelehnt (`UnterkategorieSpeichernFehler.nameBereitsVergeben`), derselbe Name unter verschiedenen Elternkategorien sowie erneutes Speichern derselben Unterkategorie sind erlaubt, `loeschen` prüft Referenzen. |
| `HaendlerRepositoryVertragsTests.swift` | „HaendlerRepository – Vertrag" | `vorschlaege` findet unabhängig von Groß-/Kleinschreibung und Diakritika, blendet archivierte Händler aus und liefert bei fehlendem Treffer eine leere Liste; `loeschen` prüft Referenzen. |
| `ZahlungsquelleRepositoryVertragsTests.swift` | „ZahlungsquelleRepository – Vertrag" | `alle` blendet archivierte aus, `loeschen` prüft Referenzen. |
| `AusgabeRepositoryVertragsTests.swift` | „AusgabeRepository – Vertrag" | Revisionsvergabe bei Neuanlage/Aktualisierung; `suchen` filtert nach Zeitraum, Kategorie, Herkunft und Volltext (Treffer sowohl in der Notiz als auch im referenzierten Händlernamen); Papierkorb ist standardmäßig ausgeblendet, `nurPapierkorb` liefert ausschließlich gelöschte Ausgaben; Sortierung nach Datum/Betrag auf-/absteigend; ein negatives `limit` wirft `AusgabenSuchfehler.ungueltigesLimit`, `limit == 0` liefert ein leeres Ergebnis statt eines Fehlers; Gleichstand bei Datum bzw. Betrag sortiert stabil sekundär nach `metadaten.id.uuidString` (in beiden Richtungen des jeweiligen Primärschlüssels geprüft); `limit` liefert bei Gleichständen über wiederholte Aufrufe dieselbe begrenzte Menge. |

Zusätzlich ergänzen `AusgabeTests.swift`, `KategorieTests.swift`, `UnterkategorieTests.swift`,
`HaendlerTests.swift` und `ZahlungsquelleTests.swift` je einen Test für `mitMetadaten(_:)`
(`EntitaetMitMetadaten`-Konformität); `AusgabeTests.swift` zusätzlich `geloescht(am:)`,
`wiederhergestellt()` und den Roundtrip beider Methoden.

**Wichtig beim Aufruf über den Test-Doppelgänger:** Weil `SpeicherFake` typischerweise alle fünf
Repository-Protokolle gleichzeitig implementiert, sind `finden(id:)` und
`alle(einschliesslichArchivierter:)` – die sich nur im Rückgabetyp unterscheiden – bei einem direkten
Aufruf auf dem konkreten `SpeicherFake` ohne Typkontext mehrdeutig. Die Vertragstests halten deshalb
für diese Aufrufe eine zusätzliche, protokolltypisierte Referenz (`let repo: any KategorieRepository
= speicher`) – genau das Muster, das reale Aufrufer über Dependency Injection ohnehin verwenden.

## Testgruppen in P2 (App-Skelett und Navigation)

Mit Paket P2 entstehen die ersten Tests der Ebene 3 unter `AusgabenUITests/AusgabenUITests.swift`
(XCTest, gegen den iOS-26-Simulator, nicht Teil von `scripts/pruefen.sh`):

| Test | Schwerpunkt |
|---|---|
| `testAlleFuenfBereicheSindErreichbar` | Alle fünf Bereiche aus F-24 (Übersicht, Ausgaben, Erfassung, Auswertungen, Verwaltung) sind über die Tableiste erreichbar. |
| `testErfassungIstDerStandardbereichAufDemIPhone` | Der beim Start ausgewählte Bereich ist „Erfassung" (F-24) und dessen Platzhalter ist ohne weiteren Tab-Wechsel sichtbar. |
| `testJederBereichZeigtNachAntippenGenauSeinenEigenenInhalt` | Tippt jeden der fünf Bereiche einzeln an und prüft über den stabilen Accessibility-Identifier des jeweiligen Platzhalter-Views bzw. (Verwaltung, seit P4) der echten Liste, dass genau dieser und kein anderer Inhalt sichtbar ist. Reine Tab-Existenz oder gleichlautende Titeltexte reichen dafür nicht. |
| `testLaunchPerformance` | Startperformance über `XCTApplicationLaunchMetric`. |

`AusgabenUITestsLaunchTests.swift` (vom Projektassistenten angelegt, unverändert) ergänzt einen
Screenshot-Test nach jedem Start.

`AusgabenTests` (App-Unit-Testtarget) bleibt in P2 bewusst ohne Testfälle – siehe
`docs/architecture/projektstruktur.md`, Abschnitt „AusgabenTests".

## Bekannte Einschränkungen in P2

- **Nur Navigation, keine Fachdaten:** Es gibt in P2 nichts, das End-to-End mit echten Ausgaben,
  Kategorien oder Regeln getestet werden könnte – diese Tests entstehen mit P4, P5, P7, P9.
- **UI-Tests nicht in der schnellen Schleife:** `xcodebuild test` läuft separat, nicht bei jedem
  `bash scripts/pruefen.sh` (ADR-010 §6, bewusste Entscheidung wegen Simulator-Laufzeit).

## Testgruppen in P4 (Stammdaten und Einrichtungsablauf)

Mit Paket P4 entstehen Domain- und UI-Tests für den überspringbaren Einrichtungsablauf (F-01) und die
Stammdatenverwaltung (F-06, F-07, F-08).

**Ebene 1** – `Tests/AusgabenDomainTests/Repositories/StammdatenEinrichtungTests.swift` (Suite
„StammdatenEinrichtung", gegen `SpeicherFake`): Standardkategorien werden bei leerem Bestand **in
Reihenfolge** angelegt (Name ↔ `sortierung` gepaart geprüft, nicht nur die Namensmenge), die übergebenen
Zahlungsquellen werden ohne Duplikate mit angelegt, „Sonstiges" ist die einzige Systemkategorie und
bleibt nicht archivierbar, wiederholter Aufruf ist idempotent (keine Duplikate), ein bereits vorhandener
– auch abweichender – Bestand bleibt unverändert (No-op). Ergänzend ein Test für
`EntitaetsMetadaten.neuAngelegt(heute:)` in `EntitaetsMetadatenTests.swift`. Diese Suite prüft die
Orchestrierungslogik; `SpeicherFake` modelliert keinen fehlschlagenden Speichervorgang und keine
Transaktionsgrenze (siehe Ebene 2 unten).

**Ebene 2 (P4-Nachbesserung)** –
`Tests/AusgabenPersistenzTests/ErsteinrichtungAbschlussPersistenzTests.swift` (Suite
„ErsteinrichtungAbschluss – Persistenz", gegen die echte SwiftData-Umsetzung mit der
`@testable`-Fehlerinjektion `SwiftDataSpeicher.naechsterTestFehlerBeimSpeichern`, analog
`TransaktionsFehlerinjektionTests.swift`): Schließt die Lücke, dass die ursprüngliche P4-Fassung der
Ersteinrichtung neun Kategorien einzeln speicherte und ein Fehler zwischen zwei Speichervorgängen einen
dauerhaften Teilbestand hinterlassen konnte, den `AusgabenApp` fälschlich als abgeschlossene Einrichtung
gewertet hätte.

| Test | Schwerpunkt |
|---|---|
| `testErfolgreicherAbschlussLegtVollstaendigenBestandAn` | Erfolgreicher Abschluss legt exakt die neun Standardkategorien in Reihenfolge (Name ↔ `sortierung`) und die gewählten Zahlungsquellen ohne Duplikate an, in genau einem `save()` (`anzahlSpeichernAufrufe == 1`). |
| `testGleichzeitigeAufrufeVerhindernDoppeltenBestand` | Zwei zeitgleiche `abschliessen(...)`-Aufrufe auf demselben `SwiftDataSpeicher` (`async let`) legen die Standardkategorien nur einmal an – Nachprüfung des im Opus-Review gefundenen TOCTOU-Befunds B-2: Idempotenzprüfung und Schreiben liegen in derselben aktor-isolierten Operation. |
| `testInjizierterFehlerHinterlaesstKeinenTeilbestand` | Ein injizierter Speicherfehler hinterlässt weder einen Kategorien- noch einen Zahlungsquellen-Teilbestand – geprüft über denselben Actor **und** über einen frischen `SwiftDataSpeicher` gegen denselben `ModelContainer` (belegt den tatsächlich persistierten Stand, nicht nur den fehlerauslösenden Context). |
| `testNeustartNachFehlgeschlagenemAbschlussZeigtEinrichtungErneut` | Über einen echten, dateibasierten Container: Nach einem fehlgeschlagenen Abschlussversuch bleibt der Kategorienbestand nach einem echten Neustart (neuer `ModelContainer` an derselben Store-Datei) leer – exakt die Bedingung, unter der `AusgabenApp.initialisieren()` die Einrichtung erneut zeigt. Ein anschließender Abschlussversuch gelingt vollständig. |
| `testWiederholungNachFehlerBleibtKorrekt` | Nach einem fehlgeschlagenen Versuch legt ein erneuter Aufruf den vollständigen Bestand ohne Duplikate an; die Änderungskennungen setzen sich lückenlos fort (der fehlgeschlagene `save()` verbraucht keine Revision aus dem Installationszähler). |

**Ebene 3** – zwei neue Testdateien unter `AusgabenUITests/`:

| Datei | Schwerpunkt |
|---|---|
| `EinrichtungUITests.swift` (**entfernt in P9.1 Schritt 5**, siehe dortige Sektion – historischer P4-Stand) | Einrichtungsablauf erscheint beim ersten Start mit den neun Standardkategorien; „Überspringen" legt sie dennoch an; „Fertig" übernimmt eine eingegebene Zahlungsquelle, „Überspringen" verwirft eine nur eingetragene, nicht bestätigte Entwurfs-Zahlungsquelle. |
| `VerwaltungUITests.swift` | Standardkategorien sind in der Verwaltung sichtbar; neue Kategorie/Zahlungsquelle anlegen; „Sonstiges" bietet keine Archivieren-Schaltfläche (F-07); eine archivierte Kategorie bleibt standardmäßig sichtbar und wird erst durch „Nur aktive anzeigen" ausgeblendet. |

**Testisolation über einen In-Memory-Speicher:** Ab P4 persistiert die App produktiv über einen
echten, dateibasierten `ModelContainer` (`AusgabenApp`, `AusgabenModelContainer.erzeugeProduktiv()`).
Damit der Einrichtungsablauf bei jedem UI-Testlauf reproduzierbar als „erster Start" beobachtbar
bleibt – unabhängig davon, was ein früherer Testlauf auf demselben Simulator bereits gespeichert hat –
setzen alle UI-Tests (`AusgabenUITests/UITestUnterstuetzung.swift`, `starteAppFrisch()`) die
Launch-Umgebungsvariable `UI_TESTS_IN_MEMORY_SPEICHER=1`. `AusgabenApp` verwendet dann
`AusgabenModelContainer.erzeugeInMemory()` statt des produktiven Containers. `starteAppNachEinrichtung()`
baut darauf auf und überspringt den Ablauf zusätzlich für Tests, die einen bereits eingerichteten
Bestand voraussetzen.

**Elementtyp-Falle bei `.toggleStyle(.button)`:** Ein `Toggle` mit `.toggleStyle(.button)` bildet sich
in der Accessibility-Hierarchie als `Switch` ab, nicht als `Button` – `app.switches[...]`, nicht
`app.buttons[...]`. Per `app.debugDescription` ermittelt, nachdem `app.buttons["verwaltung.nur_aktive_anzeigen"]`
trotz sichtbarem Element nie gefunden wurde.

## Testgruppen in P5 (Einmalige Ausgaben und Schnellerfassung)

Mit Paket P5 entstehen Domain-, Persistenz- und UI-Tests für die Zwei-Schritt-Erfassung (F-02, F-04),
das Bearbeiten bestehender Ausgaben (F-09) und die neuen Schnellkategorien (F-04).

**Ebene 1** – neue Suiten unter `Tests/AusgabenDomainTests/`:

| Datei | Suite | Schwerpunkt |
|---|---|---|
| `Erfassung/SchnellkategorienTests.swift` | „Schnellkategorien" | Angeheftete Kategorien stehen vor allen übrigen unabhängig von der Nutzung; übrige sortieren absteigend nach Nutzungshäufigkeit; fehlender Zählereintrag gilt als null; stabiler Tie-Break (Nutzung → `sortierung` → `metadaten.id`) sowohl unter angehefteten als auch unter übrigen Kategorien; archivierte Kategorien werden nie vorgeschlagen, auch nicht angeheftet oder häufig genutzt; `maxAnzahl` begrenzt mit fortbestehendem Vorrang für Angeheftete; `maxAnzahl <= 0` und eine leere Kategorienliste liefern eine leere Auswahl; `standardMaxAnzahl == 8` (F-04 „sechs bis acht Aktionen"). |
| `Erfassung/AusgabenNutzungszaehlerTests.swift` | „AusgabenNutzungszaehler" | Zählt Treffer korrekt je Kategorie-ID, leere Liste liefert leere Zählung, eine nicht referenzierte Kategorie-ID fehlt im Ergebnis statt mit `0` aufzutauchen. |
| `Entitaeten/KategorieTests.swift` (erweitert) | „Kategorie" | Neue Fälle für `istAngeheftet`: Vorgabewert `false`, `angeheftet()`/`geloest()` (auch für die Systemkategorie), `mitMetadaten` erhält den Wert, Codable-Roundtrip mit `istAngeheftet == true`, ein Datensatz **ohne** `istAngeheftet`-Feld (vor P5 exportiert) wird als nicht angeheftet gelesen statt abgelehnt. |
| `Basistypen/GeldbetragTests.swift` (erweitert, Opus-Nachbesserung B-1) | „Geldbetrag" | `auswerten(formatiert(x)) == x` für mehrere Beträge inklusive Tausenderpunkt und Obergrenze – `formatiert()` trennt Zahl und Eurozeichen mit einem geschützten Leerzeichen (U+00A0), das `auswerten` vor der Nachbesserung nicht akzeptierte. |

**Ebene 2** – `Tests/AusgabenPersistenzTests/MigrationTests.swift` (erweitert auf zwei `@Suite`s,
„Migration SchemaV1 -> SchemaV3" und „Migration SchemaV2 -> SchemaV3"): Migrationsplan umfasst mit
`SchemaV3` (`Kategorie.istAngeheftet`, F-04) erstmals zwei Stufen; jeder eingecheckte Fixture-Stand
(`SchemaV1`, neu: `SchemaV2`) wird bis zur aktuellen Version migriert und anhand von Datenwerten
geprüft, inklusive `istAngeheftet == false` für migrierte Kategorien (Attribut-Vorgabewert der
`.lightweight`-Stufe `migrationV2ZuV3`). Details zum neuen `SchemaV2`-Fixture in
`docs/architecture/persistenz-schema.md`. Ergänzend (Opus-Nachbesserung B-6)
`KategorieRepositoryPersistenzTests.swift`: `istAngeheftet == true` übersteht einen echten
SwiftData-Rundlauf (`speichern` → `finden`/`alle` → `geloest()` → erneut `finden`) – die
Migrationstests allein hätten ein vertauschtes oder vergessenes Feld in `KategorieMapping` nicht
entdeckt, weil sie nur den Vorgabewert `false` prüfen. Ergänzend (P5-Nachbesserung Runde 2, entspricht
Runde 3 des Opus-Reviews, Befund B-4) `AusgabeErfassungPersistenzTests.swift` (Suite „AusgabeErfassung –
Persistenz"): erfolgreicher Ablauf persistiert Händler-ID und alle Ausgabendetails korrekt; beide
Entitäten entstehen in genau einem `save()`; ein injizierter Speicherfehler hinterlässt weder Händler
noch Ausgabe noch einen fortgeschriebenen `lokalerZaehler` (geprüft über denselben **und** einen
frischen `SwiftDataSpeicher`); eine Wiederholung nach Fehler erzeugt keinen doppelten Händler (Revisionen
setzen sich lückenlos fort); `speichern` ohne neuen Händler aktualisiert nur die Ausgabe; eine Ausgabe,
deren `haendlerID` nicht auf den übergebenen neuen Händler zeigt, wird mit
`AusgabeErfassungFehler.haendlerIDStimmtNichtUeberein` abgelehnt, ohne einen Teilzustand zu hinterlassen.
Ergänzt in der gezielten Nachprüfung dieser Runde (Opus-Review-Befunde B-16/B-17): ein `neuerHaendler`
mit bereits vergebener ID wird mit `AusgabeErfassungFehler.haendlerExistiertBereits` abgelehnt, statt
stillschweigend eine zweite Zeile mit identischer ID anzulegen; eine bestehende Ausgabe kann beim
Aktualisieren gleichzeitig mit einem neuen Händler verknüpft werden (der bislang ungetestete
Produktivpfad „bestehende Ausgabe + neuer Händler"). Details zur ersetzten Zwei-Schritt-Fassung in
`docs/architecture/repository-vertraege.md`, „Zweite konkrete Ergänzung: AusgabeErfassung".

**Ebene 3** – drei neue Testdateien unter `AusgabenUITests/`, dazu Erweiterungen bestehender Dateien:

| Datei | Schwerpunkt |
|---|---|
| `ErfassungUITests.swift` | Schnellkategorien und „Weitere Details" sind ohne gültigen Betrag deaktiviert; eine Schnellkategorie speichert sofort und zeigt eine Rückgängig-Meldung; Rückgängig entfernt die soeben gespeicherte Ausgabe wieder aus der Liste; „Weitere Details" erlaubt Kategorieauswahl (auch für seltene Kategorien wie „Sonstiges") und Speichern. Ergänzt (Opus-Nachbesserung B-2): `testHaendlerVorschlagMitExaktemNamenGefolgtVonWeitererEingabeLegtNeuenHaendlerAn` – wählt einen Händler-Vorschlag, der exakt dem bereits getippten Text entspricht, ergänzt danach weiteren Text und prüft, dass ein **neuer** Händler entsteht statt der Ausgabe stillschweigend den alten zuzuordnen (K12). |
| `AusgabenListeUITests.swift` | Eine leere Liste zeigt einen Leerzustand statt einer leeren Liste; Bearbeiten einer Ausgabe aktualisiert den angezeigten Betrag; Rückgängig nach einer Bearbeitung stellt den vorherigen Betrag wieder her. Ergänzt (Opus-Nachbesserung B-1): `testBearbeitenOhneBetragsaenderungIstMoeglich` – öffnet eine Ausgabe, rührt das vorbelegte Betragsfeld nicht an und prüft, dass „Speichern" trotzdem nutzbar ist. |
| `VerwaltungUITests.swift` (erweitert, Opus-Nachbesserung B-7) | `testAnheftenBringtKategorieInDieSchnellkategorienDerErfassung` – heftet „Sonstiges" (per `sortierung` außerhalb der ungenutzten Top-8-Auswahl) in der Verwaltung an und prüft, dass sie ohne App-Neustart unter den Schnellkategorien der Erfassung erscheint; belegt nebenbei, dass `ErfassungAnsicht`s `.task` beim Tab-Wechsel erneut ausgeführt wird. |
| `ErfassungDetailUITests.swift` (neu, P5-Nachbesserung Runde 2, deckt Opus-Review-Befund B-8) | `testBearbeitenAktualisiertDatumUnterkategorieZahlungsquelleUndNotiz` – ändert Datum (Kalender-Popover: „Vorheriger Monat" + Tag 15, unabhängig vom Ausführungstag immer gültig und ohne Monatswechsel-Sonderfall), Unterkategorie, Zahlungsquelle und Notiz in einem Bearbeiten-Vorgang und öffnet den Eintrag danach erneut, um zu prüfen, dass alle vier Werte aus der Persistenz zurückgelesen wurden – die Liste selbst zeigt nur Kategorie, Händler, Betrag und Datum, nicht Unterkategorie/Zahlungsquelle/Notiz. `testHaendlerVorschlagWirdBewusstUebernommen` – legt einen Händler per Freitext an und übernimmt ihn bei einer zweiten Ausgabe bewusst über den Vorschlag; prüft dabei unmittelbar nach der Übernahme das vorbelegte Händlerfeld und das Verschwinden des Vorschlags sowie nach dem Speichern, dass die zweite Zeile in der Liste tatsächlich den übernommenen Händlernamen trägt (Opus-Review-Befund B-12: die ursprüngliche Fassung prüfte nach dem Speichern nur die Beträge, nicht den Händlerbezug selbst). `testUngueltigerBetragHaeltSchnellerfassungGesperrt`/`testUngueltigerBetragImDetailformularSperrtSpeichern` – „0", „0,00" und „abc" halten Schnellkategorien, „Weitere Details" bzw. „Speichern" gesperrt (F-03) und zeigen dabei (P5-Nachbesserung Runde 3, entspricht Runde 4 des Opus-Reviews) die konkrete, deutschsprachige Betragsmeldung sichtbar im Formular – „Der Betrag muss zwischen 0,01 € und 99.999.999,99 € liegen." bzw. „Der Betrag konnte nicht gelesen werden. Bitte im Format „12,50 €“ eingeben." je nach Art des Fehlers, nicht erst nach einem fehlgeschlagenen Speicherversuch; die Anzeige ist bewusst um 500 ms verzögert (`betragFehlerVerzoegertAnzeigen(...)`, `Ausgaben/Erfassung/BetragValidierung.swift`), damit eine flüchtig ungültige Zwischeneingabe wie „12," vor „12,50" nicht als Fehlalarm aufblitzt (Opus-Review-Befund B-19) – die Sperre selbst bleibt unverzögert wirksam. Ersterer prüft zusätzlich (Befund B-13), dass der ungültige Text tatsächlich im Feld angekommen ist, bevor Sperre und Meldung geprüft werden, sowie über `waitForNonExistence` (Befund N-9), dass die Meldung nach dem Leeren des Feldes wieder verschwindet; Letzterer prüft zusätzlich (Befund N-10) das Verschwinden nach Korrektur auf einen gültigen Betrag sowie den Formatfehler-Pfad („abc") auch im Detailformular. `testDatePickerErlaubtKeineZukuenftigenMonate` – „Nächster Monat" ist im aktuellen Kalendermonat deaktiviert (F-02); zusätzlich (Runde 3) ist ein dauerhafter deutscher Hinweistext „Nur heute oder ein vergangenes Datum ist wählbar." sichtbar, da eine zukünftige Auswahl über den Kalender strukturell gar nicht erst erreichbar ist. |

## Testgruppen in P6 (Papierkorb, Backup und JSON)

Mit Paket P6 entstehen Domain-, Persistenz- und UI-Tests für Papierkorb-Grabsteine, lokale
Sicherungsstände und den vollständigen JSON-Export/-Import (F-10, F-21, F-22, ADR-007, ADR-009).
Fester Prüfkontext: `docs/reviews/p6-akzeptanzmatrix.md`.

**Ebene 1** – neue Suiten unter `Tests/AusgabenDomainTests/`:

| Datei | Schwerpunkt |
|---|---|
| `Sicherung/ZusammenfuehrungTests.swift` | Vollständige ADR-009-§4.5-Vergleichstabelle (`vorrang(lokal:eingehend:)`, `Zusammenfuehrung.zusammenfuehren(...)`), generisch am Beispiel `Kategorie`: neu/aktualisiert/unveraendert/Konflikt, Datenfehler bei gleicher Revision+geraeteID aber abweichendem Inhalt, lokal unberührte Datensätze tauchen im Ergebnis nicht auf, Konvergenz bei wechselseitigem Import. |
| `Sicherung/AusgabeFassungGrabsteinTests.swift` | Alle drei ADR-009-§4.8-Pflichtfälle (Grabstein gegen ältere Änderung, gegen neuere Wiederherstellung, gegen gleichrangige Wiederherstellung), jeweils in beiden Vergleichsrichtungen, plus Löschung-gegen-Änderung-bei-gleicher-Revision als Standardfall. |
| `Papierkorb/PapierkorbBereinigungTests.swift` | Grenztag (30 vs. 29 Tage), mehrere/keine fällige Einträge, Idempotenz über zwei Läufe, Robustheit gegen einen fehlschlagenden Einzeltreffer (übrige Treffer werden trotzdem bereinigt, Invariante 13). |
| `Sicherung/SicherungsDateiTests.swift` | Codable-Roundtrip über alle sechs Listen, Ablehnung einer unbekannten (neueren) `formatVersion` beim Decodieren, `hoechsteRevision()`. |
| `Sicherung/SicherungsVerwaltungTests.swift` | Aufbewahrungsgrenzen an beiden Rändern (11. Stand verdrängt den ältesten nicht angehefteten; 30-Tage-Grenze), angeheftete Sicherung übersteht beide, automatisches Anheften bei `grund: .vorImport`, Anheften/Lösen, stabile Reihenfolge über `sequenz` bei Gleichstand-Tag, `daten(fuer:)`-Rundlauf. |
| `Sicherung/ReferentielleValidierungTests.swift` | Vollständiger Bestand akzeptiert; je fehlender Kategorie-/Unterkategorie-/Händler-/Zahlungsquellen-Referenz `ImportFehler.haengendeReferenzen` mit korrekten IDs; mehrere gleichzeitige Hänger vollständig aufgelistet; `unterkategorieGehoertNichtZurKategorie`; `unterkategorieOhneKategorie` auch ohne referenzierende Ausgabe; korrekt zugeordnete/unreferenzierte Fälle werden nicht fälschlich abgelehnt. |
| `Sicherung/ImportOrchestrierungTests.swift` | `formatVersion`-Ablehnung vor jeder anderen Verarbeitung; Wirkungsübersicht-Zählung je Typ (beide Modi, `vollstaendigWiederherstellen` ohne Konfliktangabe); Schreibplan erst nach vollständigen Konfliktentscheidungen erreichbar (`entscheidungenUnvollstaendig`); `beideBehalten` erzeugt neue UUID mit Namenssuffix; `eingehendeUebernehmen` behält die Änderungskennung; `lokaleBehalten` erzeugt keinen Schreibvorgang; ein konfliktbedingt referentiell unzulässiger finaler Bestand wird abgelehnt; `ausgabenLoeschen`/`grabsteineLoeschen` bei gewinnendem Grabstein bzw. gewinnender Wiederherstellung; `hoechsteGesehenRevision` über alle gesehenen, auch verlierenden Revisionen. |

**Ebene 2** – neue Suiten unter `Tests/AusgabenPersistenzTests/`:

| Datei | Schwerpunkt |
|---|---|
| `GrabsteinRepositoryPersistenzTests.swift` | `endgueltigLoeschen(...)`-Atomarität (Grabstein-Anlage + Ausgabe-Löschung + Zähler-Anhebung in einem `sichernMitRollback()`), Fehler bei einer Ausgabe außerhalb des Papierkorbs bzw. unbekannter ID, Fehlerinjektion (geprüft über denselben **und** einen frischen `SwiftDataSpeicher`). |
| `ImportSchreiberPersistenzTests.swift` | `vollstaendigWiederherstellen`: Roundtrip aller sechs Typen, `geraeteID` unverändert, `lokalerZaehler` korrekt angehoben, vorhandener Bestand (inkl. Papierkorb/Grabsteinen) vollständig ersetzt. `zusammenfuehrenSchreiben`: Upserts, `ausgabenLoeschen`/`grabsteineLoeschen`, Grabstein-Upserts, Zähler-Anhebung über gesehene statt nur gewonnene Revisionen. Je ein Fehlerinjektionstest pro Modus. Ergänzt: Ein von `ImportOrchestrierung` referentiell abgelehnter Schreibplan erreicht `ImportSchreiber` nie (`SwiftDataSpeicher.anzahlSpeichernAufrufe` unverändert). |
| `MigrationTests.swift` (erweitert um eine dritte `@Suite`, „Migration SchemaV3 -> SchemaV4") | Neuer, dauerhaft eingecheckter `SchemaV3`-Fixture-Store, Grabstein-freier Ausgangszustand; migrierte `SDGrabstein`-Tabelle ist leer, aber lesbar; `endgueltigLoeschen(...)` funktioniert unmittelbar nach der Migration. |
| `AusgabenModelContainerMigrationssicherungTests.swift` | Kopie entsteht vor dem Öffnen bei vorhandener Store-Datei, kein Fehler beim allerersten Start ohne Store-Datei, wiederholte Starts überschreiben dieselbe(n) Zieldatei(en) statt zu akkumulieren, Kopie enthält den Stand vor dem letzten Öffnen, ein Kopierfehler blockiert den Container-Start nicht. Nutzt den testbaren Kern `erzeugeProduktiv(anwendungsUnterstuetzungsVerzeichnis:dateiname:)` mit einem temporären statt dem echten `Application Support`-Verzeichnis. |

**Ebene 3** – zwei neue Testdateien unter `AusgabenUITests/`:

| Datei | Schwerpunkt |
|---|---|
| `PapierkorbUITests.swift` | Eine über eine Schnellkategorie erfasste und unmittelbar per „Rückgängig" gelöschte Ausgabe erscheint im Papierkorb; „Wiederherstellen" bringt sie zurück in die reguläre Ausgabenliste. |
| `SicherungImportUITests.swift` | „Jetzt sichern" erzeugt sichtbar einen neuen Stand in der Sicherungen-Liste. Für den Import-Ablauf: Die Wirkungsübersicht ist vor jeder Bestätigung sichtbar; ein Abbruch danach hinterlässt keinen neuen Sicherungsstand; eine referentiell unvollständige Testdatei zeigt vor jeder Bestätigung eine deutsche Fehlermeldung und erzeugt ebenfalls keinen neuen Sicherungsstand. Der System-Dateidialog (`UIDocumentPickerViewController`) lässt sich nicht zuverlässig über XCUITest bedienen – `ImportAnsicht` liest deshalb testweise über `UI_TESTS_IMPORT_DATEI_PFAD` eine vorbereitete Testdatei ein, statt den Dialog zu öffnen (analog `UI_TESTS_IN_MEMORY_SPEICHER`). **`testFortfahrenIstBeiUnentschiedenemKonfliktGesperrt`** (P6-Fix-Commit, Opus-Review-Befund B-2 – eine frühere Fassung dieser Zeile behauptete fälschlich, ein echter Merge-Konflikt sei über einen Black-Box-UI-Test nicht erzeugbar): baut einen echten `Vorrang.konflikt` (ADR-009 §4.5) vollständig deterministisch über zwei sequenzielle Importe derselben Test-`id`/`revision` mit abweichender `geraeteID` auf – möglich, weil `zusammenfuehrenSchreiben` die Änderungskennung einer „neu"/„aktualisiert" klassifizierten Fassung unverändert aus der Datei übernimmt (ADR-009 §4.4), der erste Import also eine exakt bekannte lokale Kennung hinterlässt. Prüft: „Fortfahren" ist bei offenem Konflikt gesperrt (`isEnabled == false`), ein Abbruch währenddessen hinterlässt keinen neuen Sicherungsstand, nach einer Sammelentscheidung wird „Fortfahren" nutzbar und der abgeschlossene Import legt eine weitere Sicherung an. |

> **D-8 – behoben (Schritt 4, Import-UI-Absicherung; ursprünglich gefunden in P9.1 Schritt 2).**
> Aktueller Stand zuerst, damit dieser Kasten nicht wie ein offener Defekt gelesen wird: Alle drei
> betroffenen Tests sind seit der unten beschriebenen Behebung reproduzierbar grün. Details und
> Testläufe: `docs/reviews/p9-1-schritt-4-review.md`, Abschnitt „Nachtrag".
>
> **Historischer Befund (Stand Schritt 4, vor der Behebung).**
> `testWirkungsuebersichtIstVorDerBestaetigungSichtbarUndAbbruchHinterlaesstKeineSicherung`,
> `testReferentiellUnvollstaendigeDateiZeigtFehlermeldungOhneNeuenSicherungsstand` und
> `testFortfahrenIstBeiUnentschiedenemKonfliktGesperrt` brachen jeweils in `oeffneSicherungen(_:)` ab –
> die Verwaltungsliste lieferte den Eintrag `verwaltung.sicherung.eintrag` nicht innerhalb der
> Wartezeit. Die oben beschriebenen Zusicherungen waren zu diesem Zeitpunkt nicht abgesichert.
>
> **Ursache (Korrelation, kein isolierter Beweis – siehe die Einordnung unten).** Genau diese drei
> Tests bauten ihre `XCUIApplication` selbst und setzten `UI_TESTS_AUTOFOKUS_DEAKTIVIERT` **nicht**,
> das `starteAppFrisch(mitAutofokus:)` für alle übrigen Tests setzt. Der vierte Test derselben Datei,
> `testJetztSichernErzeugtSichtbarenNeuenStand`, durchlief dieselbe Hilfsmethode `oeffneSicherungen`,
> startete aber über `starteAppNachEinrichtung()` – und war grün. Das passt zu der in
> `ErfassungAnsicht.swift` (D-5) dokumentierten Simulator-Eigenheit des Autofokus.
>
> **Nicht durch Schritt 4 verursacht.** Der Arbeitsbaum von Schritt 4 wurde gestasht und dieselben drei
> Tests auf dem unveränderten Basis-Commit `1f52326` ausgeführt: identischer Fehlschlag. Schritt 4
> fasste `SicherungImportUITests.swift` nicht an.
>
> **Behoben.** `starteAppFrisch(mitAutofokus:mitImportDatei:)`/`starteAppNachEinrichtung(mitAutofokus:
> mitImportDatei:)` (`UITestUnterstuetzung.swift`) erhielten einen optionalen `mitImportDatei`-Parameter,
> der zusätzlich `UI_TESTS_IMPORT_DATEI_PFAD` setzt. Alle drei Tests starten seither über diesen
> gemeinsamen Starthelfer statt eine eigene `XCUIApplication` aufzubauen – Importdatei und alle
> fachlichen Zusicherungen blieben dabei unverändert, und alle drei Tests sind seither reproduzierbar
> grün. Das ist ein starkes Indiz für die oben beschriebene Korrelation, **kein isolierter Beweis**:
> Die Umstellung tauschte den Starthelfer als Ganzes aus, nicht nur die eine fehlende
> Umgebungsvariable – eine strikt isolierte
> Gegenprobe wurde nicht zusätzlich durchgeführt.

### Ein Herkunft-Codable-Fallstrick, per Decodierfehler diagnostiziert

`Herkunft` (`enum Herkunft: Codable`, keine Rohwerte) wird von Swifts automatischer
Codable-Synthese **nicht** als bloßer String kodiert, sondern nach dem Muster für Enums mit
assoziierten Werten (SE-0295) als einelementiges Objekt, z. B. `{"manuell":{}}`. Beim Handbau eines
JSON-Testfixtures für `SicherungImportUITests.swift` führte die (falsche) Annahme einer reinen
String-Kodierung (`"herkunft": "manuell"`) zu `DecodingError.typeMismatch` beim Decodieren von
`Ausgabe`. Produktionscode ist davon nicht betroffen: `AusgabeMapping.swift` bildet `herkunft` für
die SwiftData-Persistenz bewusst **nicht** über `Herkunft`s `Codable`-Konformität ab, sondern über
eine feste, manuell gepflegte String-Zuordnung; `ExportErzeugung`/`SicherungsDatei` verwenden
`Herkunft`s Codable-Konformität dagegen tatsächlich (Im- und Export sind symmetrisch, daher
funktioniert der reguläre Rundlauf korrekt) – nur handgeschriebenes JSON in Tests muss diese Form
kennen.

### Zwei SwiftUI-Fallstricke, per `app.debugDescription` diagnostiziert

Beide betreffen ausschließlich die Oberfläche, nicht die Fachlogik, sind aber beim nächsten
UI-Test-lastigen Paket relevant und deshalb hier zusätzlich zur Kurzfassung in
`docs/architecture/projektstruktur.md` („Bekannte Einschränkungen") festgehalten:

- **`.accessibilityIdentifier(...)` auf einem `VStack`-Container kann Kind-Identifier überschreiben.**
  Ein Identifier direkt auf `ErfassungAnsicht`s äußerem `VStack` überschrieb dort den Identifier des
  Betragsfelds und des „Weitere Details"-Buttons, obwohl beide einen eigenen
  `.accessibilityIdentifier(...)` trugen – `app.textFields["erfassung.betrag"]` fand daraufhin nichts
  mehr. Ein `List`/`Form`-Container ist davon nicht betroffen (z. B. `einrichtung.ansicht`). Behoben
  durch Entfernen des Wrapper-Identifiers; die P2-Navigationstests identifizieren den
  Erfassung-Bereich seither über `erfassung.betrag` statt eines Container-Identifiers.
- **`.sheet(isPresented:)` mit separatem `Bool` + optionalem Zustand ist bei Listenzeilen
  unzuverlässig.** `AusgabenListeAnsicht` setzte in einer Zeile sowohl eine `Ausgabe?`-Auswahl als
  auch ein Sichtbarkeits-Flag; der präsentierte Bearbeiten-Dialog blieb dabei vereinzelt leer (leerer
  Sheet-Container in der Accessibility-Hierarchie, kein `erfassung.detail.betrag`-Feld), weil SwiftUI
  den Sheet-Inhalt auswertete, bevor die zugehörige Ausgabe im selben Zustands-Update sichtbar war.
  Behoben durch `.sheet(item:)` mit einer lokalen `Identifiable`-Auswahl, die Anzeige und Inhalt an
  denselben Wert bindet.

## Testgruppen in P7 (Wiederkehrende Fachlogik)

Mit Paket P7 entstehen Domain-, Persistenz- und ein UI-Test für Serien, versionierte Regeln,
materialisierte Vorkommnisse, Pausen, Kündigung und die automatischen Erzeugungsauslöser (F-11 bis
F-16, ADR-005). Fester Prüfkontext: `docs/reviews/p7-akzeptanzmatrix.md`.

**Ebene 1** – neue Suiten unter `Tests/AusgabenDomainTests/Wiederholung/`, gegen einen eigenen
Test-Doppelgänger `WiederholungsSpeicherFake` (`Testhilfen/WiederholungsSpeicherFake.swift`, ein
`actor`, **keine Produktivimplementierung**, analog `SpeicherFake`):

| Datei | Schwerpunkt |
|---|---|
| `WiederholungsFaelligkeitsberechnungTests.swift` | Monatsanker 31 über 24 Folgemonate inklusive Schaltjahr; reine Inhaltsänderung liefert identische Fälligkeitsdaten (Regressionstest gegen K3); Intervall-/Ankerwechsel ab Stichtag; Stichtag auf bereits materialisiertes Vorkommnis; `erzeugungAb` bleibt Untergrenze auch bei rückwirkendem Stichtag; Termin in offener Pause nie geliefert, auch nicht nach Fortsetzen; `beendetAm`-Grenzfall (Tag selbst ausgeschlossen, Vortag eingeschlossen); zwei aufeinanderfolgende Zeitplanwechsel ohne Überlappung/Lücke; leere Versionenliste. |
| `WiederholungsVorschauTests.swift` | Nur Termine `> heute`; ein explizit übersprungener künftiger Termin fehlt; Vorschau einer gekündigten/pausierten Serie liefert verkürzte/leere Liste. |
| `TerminankerAbleitungTests.swift` | `Terminanker.abgeleitet(aus:einheit:)` für alle vier Einheiten. |
| `WiederholungsSerieTests.swift`/`WiederholungsRegelVersionTests.swift`/`WiederholungsVorkommnisTests.swift`/`WiederholungspauseTests.swift` | Validierung (Zeitraum, Anker-Einheit-Konsistenz, Status-/Ausgabebezug-Konsistenz), Wither-Methoden, `mitMetadaten`, Codable-Roundtrip und Ablehnung manipulierter Datensätze. |
| `WiederholungsRegelAnlageTests.swift` | Reine `WiederholungsRegelAnlagePlanung` (F-16: `startdatum`/`heute`-Fälle, Ankerableitung je Einheit, expliziter Anker bleibt erhalten) sowie gegen den Fake: erfolgreiche Anlage, fehlende Wahl hinterlässt keinen Schreibvorgang. |
| `WiederholungsRegelAenderungTests.swift` | Reine `WiederholungsRegelAenderungPlanung` (Inhalts- vs. Zeitplanänderung, auch der Fall eines legitimen `nil`-Ankers bei `.tage`; ungültiger Stichtag) sowie gegen den Fake: erfolgreiche Änderung, Ablehnung bei unbekannter Serie. |
| `WiederholungsErzeugungTests.swift` | Ein Lauf über mehrere gleichzeitig fällige Fake-Serien erzeugt alle fehlenden Termine, unbeteiligte (pausierte/leere) Serien tragen nichts bei; doppelter/überlappender Lauf ohne weitere Datensätze; „Nacherzeugung nach vorheriger Ablehnung" (F-16/Entscheidung 5: `.nurAbHeute` erzeugt nie die zuvor abgelehnten Vergangenheitstermine); eine bearbeitete Einzelausnahme und eine spätere Regeländerung zum selben Stichtag bleiben unabhängig. |
| `WiederholungsErzeugungsLaufTests.swift` | **Entscheidung 8, Reentranz-Nachweis mit echter Unterbrechung:** ein Fake mit `Task.sleep` im Methodenrumpf und einem isolierten `AufrufZaehler` belegt, dass zwei mit `async let` gleichzeitig ausgelöste Aufrufe – der zweite eintreffend während der künstlichen Verzögerung des ersten – sich dieselbe, exakt einmal ausgeführte Task teilen (unterschiedliche Ergebnis-Markierung je tatsächlicher Ausführung deckt eine fehlerhafte Implementierung ohne `laufenderTask`-Sperre auf); ein dritter, erst nach Abschluss ausgelöster Aufruf startet einen neuen, unabhängigen Lauf; ein Fehlschlag der geteilten Task erreicht alle wartenden Aufrufer, danach ist die Sperre wieder frei. |
| `WiederholungsRegelverwaltungTests.swift` | `serieAnlegen`/`regelAendern` liefern exakt die im selben Lauf neu erzeugten Ausgaben der jeweils eigenen Serie, auch wenn zeitgleich andere Serien existieren. |
| `WiederholungsAusnahmeBearbeitungTests.swift` | Markiert Vorkommnis korrekt, aktualisiert verknüpfte Ausgabe; inkonsistente Zuordnung sowie unbekannte `vorkommnisID` werden abgelehnt. |

**Ebene 2** – neue Suiten unter `Tests/AusgabenPersistenzTests/`, gegen die echte SwiftData-Umsetzung:

| Datei | Schwerpunkt |
|---|---|
| `WiederholungRepositoriesPersistenzTests.swift` | Revisionsvergabe; `versionen(serieID:)` sortiert nach `wirksamAb`; K1-Eindeutigkeit `(serieID, faelligkeitsdatum)` über einen echten SwiftData-Rundlauf (`WiederholungsVorkommnisFehler.terminBereitsVorhanden`, kein Konflikt mit einer anderen Serie); `Wiederholungspause`-Rundtrip inklusive `fortgesetzt(ab:)`. |
| `WiederholungsRegelAnlagePersistenzTests.swift` | Atomarität (Serie + Version in genau einem `save()`), Fehlerinjektion (kein Teilzustand, geprüft über denselben und einen frischen `SwiftDataSpeicher`), `nacherzeugungswahlErforderlich` ohne Schreibvorgang. |
| `WiederholungsRegelAenderungPersistenzTests.swift` | Atomarität (Schließen + Neuanlage in genau einem `save()`), Fehlerinjektion, ungültiger Stichtag ohne Schreibvorgang. |
| `WiederholungsErzeugungPersistenzTests.swift` | Ein Lauf über drei gleichzeitig fällige Serien (mehrere Termine, pausiert, bereits vollständig erzeugt) schreibt alle neuen Zeilen in genau einem `save()`; Fehlerinjektion mitten in einem solchen Mehr-Serien-Lauf hinterlässt für keine beteiligte Serie einen Teilbestand; Absturz-während-Erzeugung mit mehreren fälligen Terminen derselben Serie; ein Lauf ohne fällige Serie liefert ein leeres Ergebnis, keinen Fehler. |
| `WiederholungsErzeugungsLaufPersistenzTests.swift` | Gegen einen echten `SwiftDataSpeicher` (keine künstliche Verzögerung nötig, echte SwiftData-I/O suspendiert bereits real): zwei mit `async let` gleichzeitig ausgelöste `durchfuehren(heute:)`-Aufrufe erzeugen zusammen exakt dieselbe Menge wie ein einzelner, `anzahlSpeichernAufrufe == 1`. |
| `WiederholungsAusnahmeBearbeitungPersistenzTests.swift` | Atomarität, Fehlerinjektion, inkonsistente Zuordnung ohne Schreibvorgang. |
| `MigrationTests.swift` (vierte `@Suite`, „Migration SchemaV4 -> SchemaV5") | Neuer, dauerhaft eingecheckter `SchemaV4`-Fixture-Store; vier neue Tabellen leer, aber lesbar; ein vollständiger Erzeugungslauf funktioniert unmittelbar nach der Migration. |

**Ebene 3** – eine neue Testdatei unter `AusgabenUITests/`:

| Datei | Schwerpunkt |
|---|---|
| `WiederholungErzeugungAppStartUITests.swift` (Entscheidung 12) | Mit `UI_TESTS_IN_MEMORY_SPEICHER=1` **und** `UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE=1` gestartet – die geseedete, rückdatierte Beispielserie erzeugt beim App-Start ohne jede manuelle Interaktion sichtbar wiederkehrend erzeugte Ausgaben in der Ausgabenliste. |

Vordergrund-Wechsel und Datumswechsel während der Laufzeit bleiben bewusst ohne eigenen XCUITest
(Hintergrund-/Vordergrund-Simulation und simulierter Tageswechsel sind in XCUITest/Simulator bekannt
unzuverlässig): Die fachliche Korrektheit ist durch die Ebene-1/2-Tests von
`WiederholungsErzeugungsLauf`/`WiederholungsErzeugung` vollständig abgedeckt, die drei- bis
vierzeiligen Weiterleitungsmethoden `beiVordergrund()`/`beiDatumswechsel()`
(`WiederholungsErzeugungsAusloeser`) selbst bleiben bewusst ungetestete, minimale Glue-Code – analog
`AusgabenModelContainer.erzeugeProduktiv()`.

**Umgebungsbedingte Einschränkung dieser Runde:** `xcodebuild test` scheiterte im ausführenden
Sandbox/CLI-Kontext an `FBSOpenApplicationServiceErrorDomain`/`RequestDenied` beim Öffnen der App auf
dem Simulator (kein GUI-Session-Zugriff) – ein reines Umgebungsproblem, kein Testfehler:
`xcodebuild build-for-testing` für Schema `Ausgaben` (App-Target **und** `AusgabenUITests`) ist
fehlerfrei durchgelaufen. Der neue UI-Test muss deshalb bei der nächsten interaktiven Ausführung auf
einem echten Xcode/Simulator-Arbeitsplatz nachvollzogen werden.

## Testgruppen in P8 (Wiederkehrende UI)

Mit Paket P8 entstehen die Regelverwaltungs-Oberfläche (Regelübersicht, Anlage, Inhalts-/
Rhythmusänderung, Einzelausnahme, Überspringen, Pause/Kündigung – F-11 bis F-16 vollständig über die
Oberfläche erreichbar) sowie – auf ausdrücklichen Benutzerauftrag vorgezogen statt als P7-Restpunkt
zurückgestellt – die strukturelle Schließung von vier zuvor dokumentierten P7-Restpunkten. Fester
Prüfkontext: `docs/reviews/p8-akzeptanzmatrix.md`.

### P7-Restpunkte, vor der UI-Implementierung geschlossen

**Ebene 1** – `Tests/AusgabenDomainTests/Wiederholung/`:

| Datei | Schwerpunkt |
|---|---|
| `WiederholungsErzeugungsLaufTests.swift` (erweitert) | **Kettenspitzen-Modell statt Schleife/`Task.yield()`:** `testHoehereGenerationErzwingtNachlaufBeiGleichemHeute` belegt, dass eine höhere angeforderte Generation auch bei identischem `heute` einen echten Nachlauf erzwingt (Snapshot-Fix). `testMehrereAufeinanderfolgendeGenerationenVerkettenJeEigenesSegment` – **vollständig deterministisch über einen neuen, nur per `@testable import` sichtbaren Testhaken `testHakenNachRegistrierung`** (kein `Task.yield()`/Timing, analog `SwiftDataSpeicher.naechsterTestFehlerBeimSpeichern`): Trifft während eines laufenden Segments 1 zunächst ein Aufrufer mit Generation 2 (verkettet Segment 2) und – bevor Segment 2 startet – ein weiterer mit Generation 3 ein, verkettet Letzterer ein **eigenes** Segment 3 an Segment 2, statt an Segment 2 anzuhängen (Nachbesserung eines vom Benutzer gefundenen Befunds: eine erste Fassung mit geteiltem `ausstehendesHeute` ließ genau das zu). `testAbbruchDesWartersUnterbrichtLaufkoerperNichtUndRaeumtSperreNichtVorzeitig` – ein kooperativ abgebrochener wartender Aufrufer unterbricht weder den Laufkörper noch räumt er die Sperre vorzeitig. |

**Neu: erste echte App-Target-Unit-Tests seit P2** (`AusgabenTests`, bislang bewusst leer – siehe Kommentar dort):

| Datei | Schwerpunkt |
|---|---|
| `LadekoordinatorTests.swift` | Deterministischer Nachweis für `Ladekoordinator` (serialisiert `AusgabenListeAnsicht`s überlappende `laden()`-Auslöser, schließt den vormaligen Opus-Review-Befund R-2): Der zuletzt gestartete Durchlauf ist aktuell, ältere werden es nach einem neueren Start nicht mehr – unabhängig von der tatsächlichen Abschlussreihenfolge, ohne jede Zeitsteuerung. |

### Regelverwaltung

**Ebene 1** – `Tests/AusgabenDomainTests/Wiederholung/`:

| Datei | Schwerpunkt |
|---|---|
| `WiederholungsSerieStatusTests.swift` | `aktiv`/`pausiert`/`gekuendigt` aus Serie, Pausen und `heute`; `gekuendigt` hat Vorrang vor einer gleichzeitig aktiven Pause; Grenztage der Pausenabdeckung; mehrere historische, nicht mehr greifende Pausen ergeben `aktiv`. |
| `WiederholungsNichtNacherzeugtTests.swift` | Termine zwischen Startdatum und `erzeugungAb` bei `.nurAbHeute` (Regressionstest gegen doppelte Zählung mit der realen Erzeugung); leere Liste ohne Rückstand bzw. bei `.vergangeneTermineNacherzeugen`; ein Zeitplanwechsel vor `erzeugungAb` wird korrekt über beide Epochen berücksichtigt; eine Pause vor `erzeugungAb` unterdrückt auch hier die entsprechenden Termine. |

**Ebene 2** – `Tests/AusgabenPersistenzTests/`:

| Datei | Schwerpunkt |
|---|---|
| `WiederholungRepositoriesPersistenzTests.swift` (erweitert) | `vorkommnis(ausgabeID:)` (P8-Akzeptanzmatrix Entscheidung 3 – Rückwärtssuche für F-14) findet das korrekte Vorkommnis über einen echten SwiftData-Rundlauf; liefert `nil` für eine unbekannte oder manuell erfasste `ausgabeID`. |

**Ebene 3** – `AusgabenUITests/RegelnUITests.swift`, alle sieben F-11–F-16-Vorgänge über echte Bedienabläufe mit gespeicherten Zuständen (Vorgänge 5 und „Vorgang 3" wurden im Rahmen der gezielten Nachbesserung zu Opus-Review-Befund B-4 nachträglich um einen echten Persistenz- bzw. Fälligkeits-Nachweis ergänzt):

| Test | Schwerpunkt |
|---|---|
| `testRegelAnlegenAbHeuteOhneF16DialogErscheintAlsAktiv` | Vorgang 1: `startdatum >= heute` benötigt keine F-16-Auswahl, „Speichern" ist sofort nutzbar, die Regel erscheint unmittelbar in der Übersicht. |
| `testRegelAnlegenMitVergangenemStartdatumErzwingtF16AuswahlMitWirkungsbeschreibung` | Vorgang 2: „Speichern" bleibt ohne getroffene F-16-Auswahl gesperrt; beide Optionen zeigen ihre eigene deutsche Wirkungsbeschreibung sichtbar, bevor „Speichern" aktivierbar wird (Entscheidung 15, Invariante 10). |
| `testInhaltAendernAendertBetragUndLaesstFaelligkeitsdatenUnveraendert` | Vorgang 3: Eine reine Inhaltsänderung übernimmt den Betrag, lässt die erste Vorschau-Fälligkeit aber unverändert (ADR-005 §4.3 – `neuerZeitplan: nil`); der vorbelegte Stichtag ist bereits gültig (Opus-Review-Befund N-2). |
| `testUebersichtTrenntAktivPausiertGekuendigt` | Legt eine Regel an, pausiert sie und prüft, dass sie danach im eigenen „Pausiert"-Abschnitt der Übersicht erscheint. |
| `testPausierenGefolgtVonFortsetzenBleibtNachErneutemLadenLadefaehig` | Pausiert eine Regel und setzt sie über ein gültiges Fortsetzungsdatum fort; kein Fehleralert, und die Ansicht bleibt nach erneutem Laden fehlerfrei aufrufbar – Regressionsschutz für Opus-Review-Befund B-1 (`Wiederholungspause.fortgesetzt(ab:)` validiert `ab > von` nicht selbst; eine ungültig persistierte Pause hätte jeden künftigen Ladevorgang über den validierenden `WiederholungspauseMapping`-Init zum Absturz gebracht). |
| `testRegelKuendigenErscheintInGekuendigtAbschnitt` | Vorgang 7 (Kündigen): Warnhinweis vor der Bestätigung sichtbar (Entscheidung 8/11); die Regel erscheint danach im „Gekündigt"-Abschnitt. |
| `testRhythmusAendernZeigtErsteNeueFaelligkeitVorBestaetigung` | Vorgang 4: Die berechnete erste neue Fälligkeit ist sichtbar, bevor „Speichern" nutzbar wird (ADR-005 §4.3.1, Invariante 3). |
| `testEinzelinstanzBearbeitenZeigtWiederkehrendHinweis` | Vorgang 5 (F-14): Eine wiederkehrend erzeugte Ausgabe zeigt beim Bearbeiten den dauerhaften Hinweis „stammt aus einer wiederkehrenden Regel" (Kapitel 4); der Persistenznachweis öffnet den Eintrag nach dem Speichern erneut über die Liste (frische Formularinstanz) und prüft die gespeicherte Notiz, statt nur das noch offene Formular zu lesen (Opus-Review-Befund B-4). |
| `testKuenftigenTerminUeberspringenBleibtDauerhaftSichtbar` | Vorgang 6: Warnhinweis vor der Bestätigung; der übersprungene Termin bleibt **nach einem erneuten Laden** (Detailansicht verlassen und erneut geöffnet) weiterhin im Abschnitt „Übersprungene Termine" sichtbar – echter Persistenznachweis, nicht nur clientseitiger Zustand (Entscheidung 13). |
| `testNichtNacherzeugteTermineWerdenAusgewiesen` | ADR-005 §4.2/Entscheidung 14: Eine mit `.nurAbHeute` und vergangenem Startdatum angelegte Regel zeigt den Abschnitt „Nicht nacherzeugte Termine". |
| `testVergangeneTermineNacherzeugenErstelltTatsaechlichAusgabenInDerVergangenheit` | Entscheidung 15: Die Wahl „vergangene Termine nacherzeugen" erzeugt tatsächlich eine Ausgabe für den vergangenen fälligen Termin (Nachweis in der Ausgabenliste), nicht nur die Regel selbst (Opus-Review-Befund B-4). |
| `testJetztAktualisierenZeigtErgebnis` | Entscheidung 9 (manuelle Auslösung): zeigt nach dem Antippen ein Ergebnis an. |

`WiederholungsAusnahmeBearbeitung` wird durch die Ebene-1/2-Tests in „Regelverwaltung" (siehe oben,
`WiederholungsAusnahmeBearbeitungTests.swift`/`WiederholungsAusnahmeBearbeitungPersistenzTests.swift`)
und durch die Ebene-3-Persistenzprüfung von `testEinzelinstanzBearbeitenZeigtWiederkehrendHinweis`
abgedeckt.

Nutzt für die Vorgänge 5/6 (bereits fällige/erzeugte Instanz vorausgesetzt) den bestehenden
`UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE`-Seed-Mechanismus aus P7, statt eine neue Regel über mehrere
App-Starts hinweg reifen zu lassen.

### Ein Lazy-`Form`-Fallstrick und ein `Section`-Identifier-Fallstrick, beim Testen dieser Runde gefunden

Beide betreffen ausschließlich die Oberfläche bzw. deren Testbarkeit, nicht die Fachlogik:

- **SwiftUIs `Form` materialisiert weit außerhalb des sichtbaren Bereichs liegende Zeilen nicht in der
  Accessibility-Hierarchie** (dieselbe Lazy-Instanziierung wie bei `List`). Ein Element weiter unten in
  einem mehrere Sections umfassenden Formular (z. B. „Kündigen" unterhalb von Status, Aktionen,
  Vorschau, Übersprungen, Nicht-nacherzeugt in `RegelDetailAnsicht`) existiert für XCUITest erst,
  nachdem tatsächlich dorthin gescrollt wurde – `waitForExistence` allein genügt nicht, auch nicht mit
  langem Timeout. `RegelnUITests.swift` löst das über einen kleinen Helfer `scrolleBisSichtbar(...)`,
  der `app.swipeUp()` wiederholt, bis das Zielelement existiert.
- **`.accessibilityIdentifier(...)` auf einem `Section`-Container innerhalb eines `Form`/`List` kann
  die Identifier enthaltener interaktiver Kindelemente überschreiben.** Ein Identifier auf der
  Vorschau-`Section` in `RegelDetailAnsicht` ließ beide „Überspringen"-Buttons denselben
  Section-Identifier statt ihres eigenen `regeln.detail.vorschau.ueberspringen` tragen (empirisch über
  eine XCUITest-Fehlerausgabe mit vollständiger Elementliste gefunden). Behoben durch Entfernen der
  Section-Identifier; Sichtbarkeit eines Abschnitts wird seither über den Section-Titeltext oder ein
  enthaltenes Kindelement geprüft, nicht über einen Identifier auf der `Section` selbst – ergänzt die
  bereits in P6 dokumentierte Fallstrick-Familie „Container-Identifier überschreibt Kind-Identifier"
  (dort: `VStack`, hier zusätzlich `Section`).

  **Bewusste Ausnahme (Schritt 4, `import.standardquelle`).**
  `ImportAnsicht.standardquellenAbschnitt` (`Ausgaben/Sicherung/ImportAnsicht.swift`) setzt ebenfalls
  `.accessibilityIdentifier("import.standardquelle")` auf die `Section` – hier folgenlos, weil der
  Abschnitt ausschließlich `LabeledContent`-Zeilen ohne eigene Identifier enthält, deren Identität
  also nichts zu überschreiben gibt. Dieselbe Vererbung tritt trotzdem auf: **jede** Zeile der Section
  (Titel, „verworfen", „danach") trägt denselben Identifier statt eines einzelnen Container-Knotens –
  siehe `SicherungImportUITests.testStandardquellenAbschnittZeigtVerworfeneMarkierungUndKuenftigeStandardquelleVorBestaetigung`,
  die deshalb gezielt über `identifier == "import.standardquelle" AND label CONTAINS[c] …` statt über
  Container-Scoping sucht.

## Testgruppen in P9 (Domänenfundament, Volltext-Fix, K14, F-20-Filterleiste, F-17-Übersicht, F-18/F-19-Auswertungen)

P9 („Übersicht, Suche und Auswertungen") umfasst das Domänen-/Persistenzfundament
(`docs/reviews/p9-akzeptanzmatrix.md` Version 1.3), die F-20-Filterleiste der Ausgabenliste, die
F-17-Übersicht und – als Schritt 3 – den F-18/F-19-Auswertungsbildschirm.

**Ebene 1** – neue Suiten unter `Tests/AusgabenDomainTests/Auswertung/`:

| Datei | Suite | Schwerpunkt |
|---|---|---|
| `AuswertungsFilterkontextTests.swift` | „AuswertungsFilterkontext" | `aktuellerFilter`/`vorperiodeFilter` übernehmen identische Nicht-Zeitraum-Felder für alle sieben `Auswertungszeitraumart`-Fälle; `mitKategorie(...)` setzt eine nicht mehr passende Unterkategorie zurück, erzwingt `unterkategorieID == nil` ohne Hauptkategorie, gilt identisch für Drill-down und Rücksprung. |
| `AuswertungTests.swift` | „Auswertung" | Gesamtsumme/Anzahl, Kategorie-/Unterkategorie-Verteilung (inkl. „ohne Unterkategorie"-Posten), wiederkehrend/unregelmäßig-Aufteilung; `monatsverlauf`/`tagesansicht` erhalten den Zeitraum als eigenes Argument und erzeugen Nullwert-Einträge für Monate/Tage ohne Ausgabe auch bei absichtlich lückenhaften Testdaten. |
| `ReferenzbestandGeneratorTests.swift` | „ReferenzbestandGenerator" | Exakte Anzahl (25.000/40/300), Wertebereichsgrenzen, referentielle Konsistenz (Unterkategorie gehört zur referenzierten Hauptkategorie), Determinismus bei gleichem Seed. |
| `AusgabenSucheTests.swift` (erweitert) | „AusgabenSuche" | `normalisierterVolltext(_:)`: `nil`/leer/reiner Whitespace werden zu `nil`, Rand-Whitespace wird getrimmt. |

**Ebene 2** – `Tests/AusgabenPersistenzTests/`:

| Datei/Bereich | Schwerpunkt |
|---|---|
| `AusgabeRepositoryPersistenzTests.swift` (erweitert) | Whitespace-Volltext verhält sich wie kein Filter (Entscheidung 14). **Fünf P9/Entscheidung-16-Regressionstests** (Sortier-Vorextraktion): je ein Fall für `datumAbsteigend`/`-aufsteigend`/`betragAbsteigend`/`-aufsteigend` mit einer bewusst konstruierten Gleichstandsgruppe, Reihenfolge gegen eine manuell vorausberechnete Erwartung geprüft (nicht nur gegen die vorherige Implementierung); ein fünfter Fall mit `limit`, das mitten durch eine Gleichstandsgruppe schneidet. |
| `AusgabeMapping.swift` (Produktivcode, keine Tests hier) | `domaene(_:)`/`domaene([_:])` nutzen seit P9 `Ausgabe.ausBestandsdaten(...)` statt eines JSON-Encode-/Decode-Rundlaufs – Verhalten unverändert, siehe `AusgabeMappingFehlerTests.swift` (unverändert grün). |
| `AuswertungsPerformanceTests.swift` (neu) | K14-Leistungsnachweis gegen den 25.000-Ausgaben-Referenzbestand (`Fixtures/Referenzbestand/`): drei Pflichtmessungen (gefilterte Listenabfrage, limit-begrenzte Abfrage, volles Jahres-Auswertungsaggregat), Warm-up + fünf Läufe + Median. Gemessene Rohwerte, Umgebung und Datum: `docs/architecture/persistenz-schema.md`, Abschnitt „P9: K14-Leistungsnachweis". |
| `Testhilfen/ReferenzbestandFixtureDaten.swift` (neu) | Einmalige (nicht Teil der regulären Testausführung) Erzeugung des eingecheckten Fixture-Stores, analog `SchemaV1FixtureDaten.swift`. |

**Herleitung der K14-Optimierungen** (Zeitraum-SQL-Prädikat, JSON-freies Mapping, Sortier-
Vorextraktion) inklusive verworfener Alternativen (rohe SQL-Aggregation, native SwiftData-
Attribut-Projektion, Schema-Split): `docs/reviews/p9-k14-replan.md`,
`docs/reviews/p9-k14-variante-b-befund.md`, `docs/reviews/p9-k14-variante-e-befund.md`.

**Ebene 3** – `AusgabenUITests/`: F-20-Filterleiste der Ausgabenliste (`AusgabenListeAnsicht` erhält
einen eigenen `AuswertungsFilterkontext` mit explizitem Default `aktuellerMonat`,
`AusgabenListeFilterleiste.swift` neu):

| Datei | Test | Schwerpunkt |
|---|---|---|
| `AusgabenListeFilterUITests.swift` (neu) | `testAusgabenlisteFilterNachKategorieUndZeitraumSchraenktErgebnisEin` | Drei über die Oberfläche persistierte Ausgaben (zwei Kategorien, eine per Bearbeiten-Formular auf den Vormonat verschoben); Zeitraumfilter „Letzte 365 Tage" und Kategoriefilter „Lebensmittel" schränken die sichtbare Liste beide tatsächlich ein, nicht nur der Standardfilter. |
| | `testAusgabenlisteVolltextsucheFindetHaendlerUndNotiz` | Zwei Ausgaben mit eindeutigem Händlernamen bzw. eindeutiger Notiz; die Suche findet beide unabhängig voneinander. |
| | `testAusgabenlisteVolltextsucheMitNurLeerzeichenZeigtVollstaendigeListe` | Ein Suchtext aus ausschließlich Leerzeichen zeigt die vollständige Liste (Entscheidung 14, jetzt auch über die Filterleiste selbst geprüft, nicht nur die Repository-Ebene). |
| | `testKategoriewechselInDerAusgabenlisteSetztNichtPassendeUnterkategorieZurueck` | Nach Auswahl einer Unterkategorie verschwindet die Unterkategorie-Auswahl vollständig, sobald auf eine Hauptkategorie ohne Unterkategorien gewechselt wird (Entscheidung 15/Invariante 13) – beobachtet über die tatsächliche Filteroberfläche. |

**Neuer Fallstrick (weitere Ausprägung der bereits oben dokumentierten Familie „Container-Identifier
überschreibt Kind-Identifier"):** Ein `.accessibilityIdentifier(...)` auf einer `Section`, die zum
Zeitpunkt der Prüfung genau ein sichtbares Kindelement enthält (hier: genau eine Ausgabe in der
Liste), überschrieb dessen eigenen, auf dem `Button` gesetzten Identifier – `"ausgabenliste.zeile"`
war dann nicht mehr auffindbar, stattdessen erschien der Section-Identifier
(`"ausgabenliste.liste"`) auf dem Zeilen-Button selbst. Behoben durch ersatzloses Entfernen des
zuvor ungenutzten Section-Identifiers; kein Test adressierte ihn.

**Bestehender Test angepasst:** `ErfassungDetailUITests.testBearbeitenAktualisiertDatumUnterkategorieZahlungsquelleUndNotiz`
verschiebt eine Ausgabe testweise auf den Vormonat und öffnet sie danach erneut über die
Ausgabenliste – seit dem neuen Standardfilter „aktueller Monat" fällt sie dabei aus der
Standardansicht heraus. Der gemeinsame Hilfsmethoden-Parameter
`ausserhalbDesAktuellenMonats` weitet den Zeitraumfilter in diesem Fall auf „Letzte 365 Tage", bevor
die Zeile gesucht wird.

**F-17-Übersicht (P9 Schritt 2):** `UebersichtAnsicht` ersetzt den Platzhalter. Eigener
`AuswertungsFilterkontext` mit fest `.aktuellerMonat` (kein Picker, Entscheidung 4); Haupt-,
Vorperioden- und Top-N-„jüngste Ausgaben"-Fetch leiten ihren `AusgabenFilter` aus demselben
Kontextwert ab (Entscheidung 3). Neuer, app-target-lokaler Typ `Vergleichswert`
(`Ausgaben/Uebersicht/Vergleichswert.swift`) berechnet den K11-Prozentvergleich zur Vorperiode – reine
Formatierungslogik ohne Fachbezug, analog `Ladekoordinator` deshalb in `AusgabenTests`, nicht
`AusgabenDomainTests`.

| Datei | Suite/Test | Schwerpunkt |
|---|---|---|
| `AusgabenTests/VergleichswertTests.swift` (neu) | „Vergleichswert" | Vorperiode mit Summe 0 liefert `.keineVergleichsdaten` statt einer Division durch null (Invariante 11); Verdopplung/Halbierung/unveränderter Betrag/leere aktuelle Periode liefern die erwarteten Prozentanteile; formatierte Anzeige enthält Vorzeichen, Wert und „%" bzw. den deutschen Hinweistext ohne Vergleichsdaten. |
| `AusgabenUITests/UebersichtUITests.swift` (neu) | `testUebersichtZeigtGesamtsummeAnzahlUndJuengsteAusgaben` | Zwei über die Schnellerfassung persistierte Ausgaben im aktuellen Monat: Gesamtsumme (69,12 €) und Anzahl (2) stimmen, beide Beträge erscheinen unter „Jüngste Ausgaben". |
| | `testUebersichtOhneVorperiodeAusgabenZeigtKeineVergleichsdaten` | Ohne Ausgaben im Vormonat zeigt der Vergleich „Keine Vergleichsdaten" statt einer falschen Prozentzahl, auch wenn der aktuelle Monat Ausgaben enthält. |
| | `testUebersichtVergleichZeigtProzentualeVeraenderungGegenueberVormonat` | Eine Ausgabe im aktuellen Monat (100,00 €) gegenüber einer per Bearbeiten-Formular auf den Vormonat verschobenen Ausgabe (50,00 €) ergibt einen tatsächlich über die Oberfläche beobachteten Vergleichswert von „+100,0 %" – belegt, dass der K11-Vergleich mit echten Daten verdrahtet ist, nicht nur der Leerfall. |

**Bestehender Test angepasst:** `AusgabenUITests.testJederBereichZeigtNachAntippenGenauSeinenEigenenInhalt`
identifiziert „Übersicht" seit F-17 über `uebersicht.ansicht` (die äußere `List`, analog
`verwaltung.liste`) statt über den entfernten Platzhalter-Identifier `platzhalter.uebersicht` – die
Übersicht ist auch ohne jede Ausgabe strukturiert sichtbar (Gesamtsumme 0 €, Anzahl 0), anders als
die Ausgabenliste, die dafür einen echten Leerzustand zeigt.

**F-18/F-19-Auswertungen (P9 Schritt 3):** `AuswertungenAnsicht` ersetzt den Platzhalter.
Eigenständiger `@State`-`AuswertungsFilterkontext` (Default `aktuellerMonat`, analog Übersicht/
Ausgabenliste) mit einer eigenen, nur für diesen Bildschirm gültigen Zeitraumauswahl über alle sieben
`Auswertungszeitraumart`-Fälle (inklusive frei gewähltem Monat und benutzerdefiniertem Zeitraum, beide
über ein eigenes Sheet mit derselben Vorab-Validierung wie in `AusgabenListeFilterleiste`, Invariante 9
– bewusst dupliziert statt geteilt, siehe Entscheidung 3). Haupt-, Vorperioden- und die `limit`-
begrenzte „größte Einzel-Ausgaben“-Abfrage leiten ihren `AusgabenFilter` ausschließlich aus diesem
Kontextwert ab. Kreisdiagramm-Drill-down (Kategorie → Unterkategorie) und Rücksprung laufen
ausschließlich über `AuswertungsFilterkontext.mitKategorie(...)` (Entscheidung 15) – kein zweiter
Filterzustand. Monatsverlauf, Tagesansicht (nur bei einem auf exakt einen Kalendermonat aufgelösten
Zeitraum – sonst ein erklärender Hinweistext statt einer irreführenden Tagesreihe über mehrere Monate),
wiederkehrend/unregelmäßig und größte Einzel-Ausgaben nutzen `Auswertung.swift` unverändert. Diagramme
über Swift Charts (`SectorMark` für die Kreisdiagramme, `BarMark` für Monatsverlauf/Tagesansicht) – erste
Nutzung dieses Frameworks im Projekt, keine externe Abhängigkeit.

| Datei | Suite/Test | Schwerpunkt |
|---|---|---|
| `AusgabenUITests/AuswertungenUITests.swift` (neu) | `testAuswertungenZeigenGleicheGesamtsummeWieUebersichtFuerDenselbenZeitraum` | UC-09-Regressionstest: Übersicht und Auswertungen zeigen für dieselben Testdaten und denselben Zeitraum (aktueller Monat) dieselbe Gesamtsumme. |
| | `testKreisdiagrammDrillDownZeigtUnterkategorienDerGewaehltenHauptkategorie` | Eine Ausgabe mit gesetzter Unterkategorie „Supermarkt“ unter „Lebensmittel“: Ein Tap auf die Kategorie-Zeile zeigt die Unterkategorie-Verteilung mit „Supermarkt“ und einen Rücksprung, der die vollständige Kategorien-Verteilung wiederherstellt. |
| | `testVergleichszeitraumZeigtKorrektenVorherigenMonat` | K11 für den Standardfall (aktueller Monat), identischer Aufbau wie der entsprechende Übersicht-Test, jetzt über die Auswertungen. |
| | `testVergleichszeitraumBeiJahreswechselIstKorrekt` | K11 über eine Jahresgrenze: Zeitraum „Anderer Monat“ auf Januar des laufenden Jahres gestellt, Vorperiode ist Dezember des Vorjahres. Die Anzahl der Kalendernavigationsschritte zu den Testdaten wird im Testcode aus dem tatsächlichen Ausführungsdatum berechnet (`Calendar`/`Date` sind hier zulässig – ADR-006 gilt für `Sources/`, nicht für Testcode), damit der Test unabhängig vom Ausführungstag deterministisch denselben Jahreswechsel-Fall trifft. |
| | `testBenutzerdefinierterZeitraumLehntMehrAlsEinJahrAb` | Ein Startdatum 24 Monate vor dem Standard-Enddatum „heute“ liegt garantiert über einem Jahr zurück, unabhängig vom Ausführungstag – die Übernahme zeigt die deutsche Fehlermeldung im Sheet statt eine Abfrage auszulösen (Invariante 9). |
| | `testLeererZeitraumZeigtLeerzustandOhneAbsturz` | „Letztes Kalenderjahr“ auf einer frischen, leeren App zeigt die erklärten Leerzustände (Kategorien, größte Ausgaben) und eine Gesamtsumme von 0 – kein Absturz, kein unerklärter leerer Diagrammbereich. |

**Fallstrick (Lists sind lazy):** Die „Größte Einzel-Ausgaben“-Section ist die letzte von sieben
Sections der Auswertungen-`List` und auf dem Simulator-Bildschirm ohne Scrollen nicht materialisiert –
ein reiner `.exists`-Check ohne vorheriges `app.swipeUp()` schlägt fehl, obwohl das Element bei
sichtbarem Bereich vorhanden wäre (SwiftUI `List` erzeugt Zeilen außerhalb des Viewports lazy, anders
als z. B. ein `VStack`). Behoben durch einen `swipeUp()` vor dem Leerzustands-Check.

**Bestehender Test angepasst:** `AusgabenUITests.testJederBereichZeigtNachAntippenGenauSeinenEigenenInhalt`
identifiziert „Auswertungen“ seit diesem Schritt über `auswertungen.ansicht` (die äußere `List`) statt
über den entfernten Platzhalter-Identifier `platzhalter.auswertungen` – wie „Übersicht“ ist auch
„Auswertungen“ ohne jede Ausgabe strukturiert sichtbar (Kennzahlen zeigen 0), nicht über einen echten
Leerzustand identifizierbar.

## P9-Nachbesserung nach Opus-Review Runde 1 (`docs/reviews/p9-review.md`)

Gebündelter Fix-Commit zu den Code-/Test-Befunden aus Runde 1 (I-1, I-3/T-5, I-4/T-2, I-5, I-6, I-7/T-6,
I-8, I-11, I-13, T-1, T-5, T-6, T-7, T-8, T-9, T-10). Neue/erweiterte Testdateien:

| Datei | Suite/Test | Schwerpunkt |
|---|---|---|
| `Tests/AusgabenDomainTests/Auswertung/AuswertungVorschauInvarianteTests.swift` (neu, I-4/T-2) | „Auswertung – Invariante 6 (Vorschau-Termine)" | Ein realer `WiederholungsErzeugung`-Lauf bis „heute" plus eine unabhängig davon berechnete `WiederholungsVorschau.kommendeTermine(...)`: Kein Vorschau-Termin-Datum erscheint unter den tatsächlich gespeicherten Ausgaben, `Auswertung.anzahl`/`gesamtsummeCent` zählen nur echte Termine. |
| `AuswertungsFilterkontextTests.swift` (erweitert, I-3) | – | `mitUnterkategorie(_:)` setzt ausschließlich das Unterkategorie-Feld; Drill-down-Test nutzt jetzt `mitUnterkategorie(...)` statt direkter Feldmutation im Testaufbau selbst (T-5). |
| `AuswertungTests.swift` (erweitert, I-7/T-6, T-7, T-8) | – | Determinismus der Kategorie-/Unterkategorie-Verteilung bei Summengleichstand (zwei Einfügereihenfolgen derselben Daten liefern dieselbe, nach `uuidString` sortierte Reihenfolge); Teilmonate an Zeitraumrändern bei `monatsverlauf`/`tagesansicht`; Leerzustand von `verteilungNachKategorie([])`/`verteilungNachUnterkategorie([], …)`. |
| `ReferenzbestandGeneratorTests.swift` (erweitert, T-9) | – | `testDeterminismus` prüft jetzt zusätzlich Kategorie-/Unterkategorie-/Händler-/Herkunft-/Notiz-Zuordnung, nicht nur `id`/`betrag`/`datum`. |
| `AuswertungsPerformanceTests.swift` (erweitert, T-1) | – | Alle drei K14-Messungen prüfen zusätzlich eine feste, unabhängig aus dem Referenzbestand per reiner Swift-`filter` vorausberechnete erwartete Trefferzahl (statt nur `median < Zielwert`). |
| `AusgabenListeFilterUITests.swift` (erweitert, I-1, I-3/T-5) | `testAusgabenlisteZeigtGefiltertenLeerzustandBeiAusgabeAusserhalbDesStandardzeitraums` | Eine Ausgabe außerhalb des Standardzeitraums (aktueller Monat) zeigt „Keine Ausgaben für diese Filterauswahl", nicht „Noch keine Ausgabe erfasst". |
| | `testSchnellerKategoriewechselZwischenZweiKategorienMitEigenenUnterkategorienZeigtNurPassendeUnterkategorien` | Schneller Wechsel Lebensmittel→Wohnen→Lebensmittel (beide mit eigener Unterkategorie) zeigt danach nur die zur aktuellen Kategorie passende Unterkategorie. |
| `AusgabenListeFilterUITests.swift` (erweitert, Runde 2, F-20/P9-Sheet-Defekt) | `testAndererMonatSheetPraesentiertUebernimmtUndFiltertKorrekt` | „Anderer Monat"-Sheet öffnet beim ersten Tap, übernimmt den gewählten Vormonat, ändert Zeitraumanzeige und Filterwirkung tatsächlich, öffnet erneut mit dem übernommenen Wert vorbelegt. |
| | `testBenutzerdefiniertSheetPraesentiertUebernimmtUndFiltertKorrekt` | Dasselbe für „Benutzerdefiniert" mit Start-/Enddatum. |
| `AuswertungenUITests.swift` (erweitert, I-5, I-6, T-10) | `testZeitraumwechselAufAnderenMonatUndBenutzerdefiniertSetztDrillDownZurueck` | „Anderer Monat"/„Benutzerdefiniert" setzen den Kreisdiagramm-Drill-down zurück, wie die übrigen fünf Zeitraumarten. |
| | `testAndererMonatErneuteAuswahlUndInitialisierungMitBestehendemWert`, `testBenutzerdefiniertErneuteAuswahlUndInitialisierungMitBestehendemWert` | Der Zeitraum-Picker lässt sich nach bereits gewählter Zeitraumart erneut öffnen und ist dabei mit dem zuvor übernommenen Wert vorbelegt, nicht mit „heute". |
| | `testVergleichszeitraumBeiJahreswechselIstKorrekt` (überarbeitet) | Arithmetik für jeden `aktuellerMonat`-Wert inklusive Januar dokumentiert; „1" (Januar) wird über eine auf Eindeutigkeit geprüfte Textselektion statt eines ungeprüften ersten Treffers ausgewählt. |
| `AuswertungenUITests.swift` (erweitert, Runde 2, I-13-Wettlaufsicherheit) | `testSchnellerKategorienwechselZeigtNurZuletztGewaehlteKategorie` | Schneller Tap Kategorie A dann B: nur der Drill-down von B gewinnt. |
| | `testZeitraumwechselDirektNachKategorieTapSetztDrillDownZurueck` | Zeitraumwechsel direkt nach Kategorie-Tap (vor Abschluss des Ladevorgangs) setzt den Drill-down zurück, statt ihn nachträglich zu setzen. |
| | `testRuecksprungGefolgtVonSofortigemErneutenDrillDown` | Rücksprung „alle Kategorien" direkt nach Kategorie-Tap, gefolgt von sofortigem erneuten Drill-down: Der zuletzt gewählte Zustand gewinnt. |

**I-6, am Simulator verifiziert (nicht nur aus dem Code geschlossen):** Der ursprüngliche Verdacht hatte
zwei Teile. Erneutes Öffnen des Zeitraum-Pickers nach bereits gewählter Zeitraumart funktioniert
tatsächlich (nicht bestätigt – SwiftUI löst den Picker-Setter hier trotz gleichbleibender
`ZeitraumOption` erneut aus). Die Sheets initialisierten dagegen empirisch bestätigt immer mit „heute"
statt mit dem zuvor übernommenen Jahr/Monat bzw. Start-/Enddatum, unabhängig von der bereits gewählten
Zeitraumart – behoben durch einen zusätzlichen `bestehenderWert: Auswertungszeitraumart`-Parameter an
den beiden Sheet-Typen in `AuswertungenAnsicht.swift` (Entscheidung 3 „kein geteilter UI-Zustand
zwischen den Bildschirmen"). Derselbe, strukturell identische Parameter wurde aus Konsistenzgründen
auch an den beiden duplizierten Sheet-Typen in `AusgabenListeFilterleiste.swift` ergänzt.

**Nachbesserung Runde 2 – Sheet-Defekt in `AusgabenListeFilterleiste` behoben (unerfüllte F-20/P9-
Anforderung):** Beim ursprünglichen Versuch, für `AusgabenListeFilterleiste.swift` dieselben zwei
I-6-Regressionstests wie für `AuswertungenAnsicht.swift` zu schreiben, öffnete sich das „Anderer
Monat"/„Benutzerdefiniert"-Sheet auf dem Ausgabenliste-Bildschirm reproduzierbar **nie**. Ursache:
`AusgabenListeFilterleiste` ist eine Kindview, die als `Section`-Inhalt in die `List` der
Ausgabenliste eingebettet wird; ihre beiden `.sheet(isPresented:)`-Modifier hingen an einer inneren
`Group` innerhalb dieser Kindview statt – wie bei `AuswertungenAnsicht`, wo die Sheets direkt an der
äußersten `List` hängen – am äußersten Container. SwiftUI präsentiert ein an eine tief eingebettete
`Section`-Kindview gehängtes Sheet auf dieser Ansicht nicht zuverlässig. Fix: Das Präsentations-
`@State` (`zeigeMonatsauswahl`, `zeigeBenutzerdefiniertenZeitraum`) wurde aus
`AusgabenListeFilterleiste` in die Elternview `AusgabenListeInhaltAnsicht` (Halterin der `List`)
gehoben und dort per `@Binding` an die Filterleiste zurückgereicht; die beiden `.sheet(...)`-Modifier
hängen jetzt – strukturell identisch zu `AuswertungenAnsicht` – direkt an der `List`-Ebene in
`AusgabenListeAnsicht.swift`. Beide Sheet-Auswahltypen (`GewaehlterMonatAuswahl`,
`BenutzerdefinierterZeitraumAuswahl`) wurden von `private` auf `internal` geändert, da sie jetzt vom
Elternfile referenziert werden. Durch dauerhafte UI-Tests abgesichert (siehe Tabelle unten):
`testAndererMonatSheetPraesentiertUebernimmtUndFiltertKorrekt` und
`testBenutzerdefiniertSheetPraesentiertUebernimmtUndFiltertKorrekt`, je mit erstmaligem Öffnen,
Übernehmen eines Werts, tatsächlicher Änderung der Zeitraumanzeige/Filterwirkung, erneutem Öffnen und
Initialisierung mit dem bestehenden Wert.

**Nachbesserung Runde 2 – I-13-Drill-down gegen veraltete asynchrone Ergebnisse abgesichert:** Der in
Runde 1 eingeführte asynchrone Drill-down (`AuswertungenAnsicht.drillDown(in:)`) lud die gültigen
Unterkategorien-IDs in einem `Task` und setzte den Filterkontext danach ungeprüft – ein schnellerer
zweiter Kategorien-Tap, ein Zeitraumwechsel oder der Rücksprung „alle Kategorien" während ein älterer
Ladevorgang noch lief, konnte danach von diesem älteren Ergebnis überschrieben werden. Fix: eine
dedizierte `Ladekoordinator`-Instanz (`drillDownLadekoordinator`, dasselbe Generationszähler-Muster
wie in `Ausgaben/Infrastruktur/Ladekoordinator.swift`) wird bei jedem Drill-down-Start und bei jedem
konkurrierenden Zustandswechsel neu inkrementiert; das Task-Ergebnis wird nur übernommen, wenn
`istAktuell()` zum Abschlusszeitpunkt noch zutrifft. Alle sechs Stellen, die den Kategorie-Filter
zurücksetzen (Zurück-Button, die fünf direkten Zeitraum-Fälle, die zwei Sheet-`onUebernehmen`-
Schließungen), rufen jetzt einheitlich `kategorieZuruecksetzen()` auf, das ebenfalls eine neue
Generation zieht und damit einen noch laufenden Drill-down-Ladevorgang invalidiert. Durch drei
dauerhafte UI-Tests abgesichert (siehe Tabelle unten):
`testSchnellerKategorienwechselZeigtNurZuletztGewaehlteKategorie`,
`testZeitraumwechselDirektNachKategorieTapSetztDrillDownZurueck`,
`testRuecksprungGefolgtVonSofortigemErneutenDrillDown`.

**I-11:** `ReferenzbestandGenerator` liegt seit dieser Nachbesserung in einem eigenen, nicht als
Bibliotheksprodukt exportierten SwiftPM-Target `AusgabenTestunterstuetzung`
(`Sources/AusgabenTestunterstuetzung/`), von dem nur `AusgabenDomainTests` und
`AusgabenPersistenzTests` abhängen – siehe `docs/architecture/projektstruktur.md`.

## P9-Nachbesserung nach gezielter Opus-Nachprüfung Runde 2 (`docs/reviews/p9-review.md`, N-1/N-2)

Die Nachprüfung des obigen Runde-2-Fix-Commits ergab einen neuen, blockierenden Befund: Der zur
Behebung von I-1 eingeführte Existenz-Fetch `suchen(AusgabenFilter(), sortierung: .datumAbsteigend,
limit: 1)` materialisierte auf dem 25.000-Ausgaben-Referenzbestand den **gesamten** nicht gelöschten
Bestand, bevor er auf eine Zeile gekürzt wurde (`limit` begrenzt bei `suchen(...)` erst *nach*
vollständigem Fetch und vollständiger Sortierung) – gemessen mit einem Median von ~790 ms, bei jedem
Bildschirmaufbau der Ausgabenliste **und** bei jedem Tastendruck in der Volltextsuche. Genau die
Kostenstelle, die K14/Entscheidung 13 eigentlich beseitigen sollte (Befund N-1). Nur N-1 selbst und der
dafür notwendige Vertragsanteil von N-2 (eng gefasste Invariante-1-Ausnahme, kein Architekturbruch)
wurden in diesem Paket behoben; N-3 bis N-10 aus derselben Nachprüfung erfüllen laut CLAUDE.md §8 kein
Blockerkriterium (kein Datenverlust, kein Sicherheitsrisiko, kein Architekturbruch, kein Scope-Bruch,
keine unerfüllte explizite Anforderung) und bleiben dokumentierte Folgearbeit, siehe
`docs/reviews/p9-review.md`.

**Fix:** Neuer, eigener Repository-Vertrag `AusgabeRepository.gibtEsAktiveAusgabe() async throws ->
Bool` (`Sources/AusgabenDomain/Repositories/AusgabeRepository.swift`) statt der Existenzfrage über
`suchen(...)`. `SwiftDataSpeicher` setzt ihn über `FetchDescriptor<SDAusgabe>.fetchLimit = 1` **ohne**
`SortDescriptor` um – SwiftData übersetzt das in ein echtes SQL `LIMIT 1`, das höchstens eine Zeile
materialisiert, nicht sortiert und nicht auf `Ausgabe` mappt (`AusgabeRepository+SwiftDataSpeicher.swift`).
`SpeicherFake` implementiert denselben Vertrag als reine `contains`-Prüfung. `AusgabenListeAnsicht.laden()`
ruft diese Existenzfrage jetzt **nur noch auf, wenn das gefilterte Hauptergebnis leer ist** – bei einem
nichtleeren Ergebnis ist bereits bewiesen, dass mindestens eine aktive Ausgabe existiert. Der bestehende
`ladekoordinator`-Schutz deckt weiterhin auch einen veralteten `gibtEsAktiveAusgabe()`-Aufruf ab (derselbe
`guard istAktuell()`-Punkt wie zuvor, jetzt nach beiden möglichen Zweigen).

| Datei | Suite/Test | Schwerpunkt |
|---|---|---|
| `AusgabeRepositoryPersistenzTests.swift` (erweitert, N-1) | „AusgabeRepository – Persistenz" (neue Fälle) | `testGibtEsAktiveAusgabeBeiLeeremBestand`, `testGibtEsAktiveAusgabeBeiAktiverAusgabe`, `testGibtEsAktiveAusgabeIgnoriertPapierkorb`, `testGibtEsAktiveAusgabeBeiGemischtemBestand` – gegen den echten `SwiftDataSpeicher`: erkennt aktive Ausgaben, ignoriert Papierkorb-Einträge, auch bei gemischtem Bestand. |
| `AusgabeRepositoryVertragsTests.swift` (erweitert, N-1) | „AusgabeRepository – Vertrag" (neue Fälle) | Dieselben drei Grundfälle gegen `SpeicherFake` (leer/aktiv/nur Papierkorb) – belegt, dass beide `AusgabeRepository`-Implementierungen denselben Vertrag erfüllen. |
| `AusgabenListeExistenzpruefungPerformanceTests.swift` (neu, N-1) | „N-1 – Existenzprüfung gegen den 25.000-Ausgaben-Referenzbestand" | `testGibtEsAktiveAusgabePerformance` – Warm-up + fünf Läufe gegen den echten Fixture-Store, Median < 100 ms (Zielwert), plus Treffer-/Semantikzusicherung (Referenzbestand enthält nachweislich aktive Ausgaben, Ergebnis muss `true` sein), damit der Test nicht vakuös bestehen kann. Gemessen: Median 0,129 ms, Minimum 0,124 ms, Maximum 0,149 ms (Mac-Host, siehe unten) – gegenüber ~790 ms des zuvor verwendeten `suchen(...)`-Umwegs. |
| `AusgabenListeFilterUITests.swift` (unverändert, deckt beide Leerzustände bereits ab) | `testAusgabenlisteZeigtGefiltertenLeerzustandBeiAusgabeAusserhalbDesStandardzeitraums`, `testAusgabenlisteVolltextsucheMitNurLeerzeichenAufLeererDatenbasisZeigtEchtenLeerzustand` | Beide Tests durchlaufen jetzt end-to-end den neuen Existenzpfad: Erster Test hat eine aktive Ausgabe außerhalb des Filters (`gibtEsAktiveAusgabe()` wird aufgerufen, liefert `true` → gefilterter Leerzustand); zweiter Test hat eine völlig leere Datenbank (`gibtEsAktiveAusgabe()` wird aufgerufen, liefert `false` → echter Leerzustand). Beide am Simulator nach der Nachbesserung erneut grün – kein neuer Test nötig, da beide Leerzustände bereits vollständig abgedeckt waren. |

**Nachweis „keine zusätzliche Existenzabfrage bei nichtleerem gefiltertem Ergebnis" (Pflichtpunkt 6 der
Nachbesserungsanweisung):** Ein automatisierter Aufruf-Zähler-Test auf Ebene von `AusgabenListeAnsicht`
selbst ist mit der bestehenden Testarchitektur dieses Pakets nicht ohne unverhältnismäßigen Zusatzaufwand
möglich – die App hat keine von der SwiftUI-View getrennte ViewModel-Schicht und keine Spy-/Zähl-Injektion
für `@Environment`-Repositories, und XCUITest ist bewusst Black-Box gegen den echten Prozess (kein Zugriff
auf interne Aufrufzähler). Der Nachweis stützt sich stattdessen auf zwei zusammen hinreichende, tatsächlich
automatisierte Belege: (1) der Quelltext selbst (`if ausgabenErgebnis.isEmpty { … gibtEsAktiveAusgabe() …
} else { existiertAktiveAusgabe = true }` – strukturell unmöglich, im `else`-Zweig eine weitere Abfrage
auszulösen) und (2) `testAusgabenlisteFilterNachKategorieUndZeitraumSchraenktErgebnisEin` sowie die übrigen
UI-Tests mit nichtleerem Ergebnis liefen nach der Nachbesserung weiterhin ohne merkliche Verzögerung durch
den Bildschirmaufbau – bei einer versehentlich immer ausgeführten Existenzabfrage wäre das auf dem
25.000er-Referenzbestand mit ~790 ms pro Aufruf empirisch sofort aufgefallen (ist auf den kleinen
UI-Test-Datenbeständen selbst allerdings nicht aussagekräftig genug für eine harte Zeitzusicherung, siehe
`AusgabenListeExistenzpruefungPerformanceTests.swift` für die harte Messung gegen den großen Bestand statt
dessen).

## Testgruppen in P9.1 Schritt 2 (Erfassungsfokus und Papierkorb-Aktion)

Schritt 2 der P9.1-Akzeptanzmatrix (`docs/reviews/p9-1-akzeptanzmatrix.md` Version 1.2) behebt D-5
(Betragsfeld-Autofokus), D-6 („In den Papierkorb“ im Bearbeiten-Formular) und D-7
(Tastaturführung, simulatorgeprüft).

**D-5 – Betragsfeld-Autofokus, endgültiges Verhalten:**

- Das Betragsfeld wird genau einmal je vollständigem App-Start automatisch fokussiert
  (`ErfassungAnsicht.swift`, gebunden an `.task`, das nur einmal für die Lebensdauer der View läuft).
- Innerhalb derselben App-Sitzung wird der Fokus bei einer Rückkehr zum Erfassungsreiter nach einem
  bloßen Tab-Wechsel **nicht erneut aktiv angefordert**.
- Ob ein zuvor bestehender UIKit-Fokus bzw. eine sichtbare Tastatur bei einem Tab-Wechsel am echten
  Gerät bestehen bleibt, ist **kein Simulator-Abnahmekriterium** und wird nicht als bestätigte
  SwiftUI-Plattformgrenze behauptet – das wird beim nächsten iPhone-Build unter G-4 rein beobachtend
  geprüft. Zeigt das Gerät dabei ein störendes Verhalten, wird auf Basis dieses realen Befunds ein
  eigenes, separates UX-Fixpaket geplant statt spekulativ vorab.
- UI-Testmodus `UI_TESTS_AUTOFOKUS_DEAKTIVIERT` (`starteAppFrisch(mitAutofokus:)`,
  `UITestUnterstuetzung.swift`): Vorgabe `false` für alle fachfremden UI-Tests, `true` ausschließlich
  in den beiden aktiven D-5-Tests (`ErfassungUITests`).

**Ebene 3** – `AusgabenUITests/`:

| Datei | Test | Schwerpunkt |
|---|---|---|
| `ErfassungUITests.swift` | `testBetragsfeldIstBeimOeffnenDesErfassungsreitersFokussiert` | Direkte Betragseingabe ohne vorherigen Tap unmittelbar nach vollständigem App-Start. |
| | `testAutofokusGreiftBeiJedemNeuenVollstaendigenAppStartErneut` | App beenden und neu starten (`app.terminate()` + `starteAppNachEinrichtung(mitAutofokus: true)`) – der Autofokus greift bei jedem neuen vollständigen App-Start erneut, nicht nur beim allerersten Prozessstart eines Testlaufs. |
| | `testSchnellerfassungHinterlaesstKeinFokussiertesBetragsfeld` | Ein erfolgreicher Schnellkategorie-Speichervorgang hinterlässt kein fokussiertes Betragsfeld (unverändert seit vor D-5); ein unmittelbar folgender Tab-Wechsel bleibt uneingeschränkt möglich. |
| `ErfassungDetailUITests.swift` | `testInDenPapierkorbVerschobeneAusgabeErscheintImPapierkorbUndKannWiederhergestelltWerden` | D-6: „In den Papierkorb“ im Bearbeiten-Formular verschiebt die Ausgabe reversibel (F-10/K5), Formular schließt korrekt, Liste aktualisiert sich, Wiederherstellung über den Papierkorb funktioniert. |
| | `testPapierkorbSchaltflaecheNurBeimBearbeitenNichtBeiNeuanlage` | Die Papierkorb-Aktion existiert nur beim Bearbeiten einer bestehenden Ausgabe, nicht bei einer Neuanlage. |

**Verworfene D-5-Ansätze (dokumentiert, damit sie nicht erneut versucht werden):** Drei
unterschiedliche Mechanismen, um einen Tab-Wechsel weg von „Erfassung“ zuverlässig zu erkennen und
den UIKit-Responder abzumelden, wurden erprobt und wieder verworfen, nachdem sie einen konkreten
Regressionstest reproduzierbar brachen: `onAppear`/`onDisappear` am Tab-Inhalt (feuern bei einem
Tab-Wechsel innerhalb der verwendeten `TabView`/`Tab(value:)`-API nachweislich nicht), ein
`@Environment`-Wert für den aktiven Bereich mit `.onChange(...)`, sowie eine reguläre UIKit-
Responder-Abmeldung (`UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
...)`) zentral in `WurzelAnsicht` am Wechsel der `TabView`-Selection. Alle drei zeigten dasselbe
Symptom (Betragsfeld nach Tab-Wechsel weg und zurück weiterhin fokussiert). Da die reale
Bedienbarkeit unmittelbar nach dem Autofokus laut Benutzerentscheidung kein
Simulator-Abnahmekriterium ist, wurde keiner dieser Ansätze übernommen – das Produktverhalten
beschränkt sich auf den einmaligen `.task`-gebundenen Autofokus oben.

**Ungeklärt flakiger, nicht Schritt 2 zuzurechnender Test:**
`ErfassungUITests.testHaendlerVorschlagMitExaktemNamenGefolgtVonWeitererEingabeLegtNeuenHaendlerAn`
schlug während der Diagnose zu Schritt 2 **sporadisch** fehl – abhängig von Ausführungsreihenfolge
und Timing, nicht bei jedem Lauf. Das Verhalten trat sowohl mit dem vollständigen
P9.1-Schritt-2-Diff als auch auf dem unveränderten Baseline-Commit `9aa0683` (vor Schritt 2) auf und
ist damit **keine nachgewiesene Schritt-2-Regression**. Im abschließenden gezielten Lauf bestanden
**alle 16 Schritt-2-UI-Tests einschließlich dieses Händlertests**.

Die Ursache der beobachteten Flakiness ist **nicht geklärt**. Der Test bleibt deshalb unverändert
aktiv – kein `XCTSkip`, kein `XCTExpectedFailure`, keine Abschwächung der Zusicherungen. Tritt der
Fehlschlag erneut auf, ist er mit **Ausführungsreihenfolge, Simulatorzustand und vollständiger
Fehlermeldung** zu dokumentieren und im abschließenden P9.1-Review zu berücksichtigen.

**Offene P9.1-Geräteprüfungen:** G-0 (Gerätebuild mit lokaler Signing-Konfiguration), G-3
(Autofokus und Dezimaltastatur), G-4 (Tab-Wechsel weg und zurück, Tastaturverhalten – siehe D-5
oben) und G-5 (Sichtbarkeit der Detailfelder über der echten Tastatur, D-7) bleiben nach Schritt 2
offen. Beim nächsten iPhone-Build müssen sie gemeinsam mit dem Benutzer vorgeführt und bestätigt
werden; keine Geräteinstallation und keine Aufforderung, das iPhone vorher anzuschließen.

## Testgruppen in P9.1 Schritt 3 (SchemaV6, Migration und Domänenfelder)

Schritt 3 der P9.1-Akzeptanzmatrix führt das Datenmodell ein, auf dem die späteren Schritte aufsetzen –
noch ohne jede Oberfläche. Er ist der schwerst reversible Teil des Pakets (Stopp B), weshalb die
Prüfungen ausdrücklich Datenwerte vergleichen und nicht nur ein gelingendes Öffnen des Stores.

| Testgruppe | Prüft |
|---|---|
| `HaendlerTests` (erweitert, **T-11**) | `symbol` und `logo` gleichzeitig werden abgelehnt (`HaendlerFehler.symbolUndLogoGleichzeitig`, I-4); jedes für sich und keines von beiden bleibt gültig; `archivieren()`/`entarchivieren()`/`mitMetadaten(...)` erhalten Standardkategorie, Symbol und Logo; Codable-Rundlauf mit den neuen Feldern; ein Händler-JSON **ohne** die neuen Felder (Formatversion 1) bleibt lesbar. |
| `ZahlungsquelleTests` (erweitert) | `istStandard` hat den Vorgabewert `false`; `archivieren()` lässt die Markierung bewusst unverändert (die Auflösung „archivierte Standardquelle" gehört nach E-10/I-6 in **eine** Transaktion mit der Umsetzung); Codable-Rundlauf; ein Zahlungsquellen-JSON ohne `istStandard` bleibt lesbar. |
| `HaendlerStandardkategorieUndLogoPersistenzTests` (neu, **T-12** bis **T-15**) | Vollständiger Logo-Deskriptor überlebt Schreiben und Lesen unverändert; Symbol statt Logo liefert kein Logo; das Entfernen des Logos löscht **alle vier** Deskriptorfelder; **jede** der acht partiellen Feldkombinationen wird als `HaendlerMappingFehler.unvollstaendigerLogoDeskriptor` gemeldet statt still verworfen; alle vier `nil` bedeutet schlicht „kein Logo"; das Ändern der Händler-Standardkategorie lässt **jede** bestehende Ausgabe – aktive wie im Papierkorb – im Vollwertvergleich inklusive Revision unverändert (I-1); eine unbekannte `standardKategorieID` wird abgelehnt, ohne den Installationszustand zu berühren; eine vorhandene, auch archivierte Kategorie wird angenommen; eine als Standardkategorie referenzierte Kategorie ist nicht löschbar und wird es nach dem Lösen des Verweises. |
| `MigrationTests.swift`, fünfte `@Suite` („Migration SchemaV5 -> SchemaV6", **T-18**) | Neuer, dauerhaft eingecheckter und **vollständig belegter** `SchemaV5`-Fixture-Store: Installationszustand, drei Kategorien (inkl. archivierter), Unterkategorie, zwei Händler (inkl. archivierter), zwei Zahlungsquellen, drei Ausgaben (regulär, wiederkehrend, im Papierkorb), Grabstein sowie Serie, Regelversion, zwei Vorkommnisse und Pause – jeweils wertgenau nach der Migration geprüft. Zusätzlich: keine Zahlungsquelle ist Standard, kein Händler hat eine Standardkategorie, „Bar" entsteht nicht (I-11), und auf dem migrierten Bestand lässt sich unmittelbar schreiben. |
| `MigrationTests.swift`, alle fünf Suiten (**T-18a**) | Die vier bestehenden Fixture-Stände (`SchemaV1`–`SchemaV4`) migrieren weiterhin durch – seit P9.1 bis `SchemaV6`. Je Suite prüft ein eigener Test, dass die neuen `SchemaV6`-Attribute ihre Vorgabewerte tragen. Die Suiten heißen entsprechend „Migration SchemaVn -> SchemaV6". |
| `MigrationTests.swift`, `@Suite` „T-44 – Update-Simulation SchemaV5 -> SchemaV6" (**T-44**) | Bildet den Gerätefall nach: dateibasierter Store mit vollständigem Bestand entsteht **im Testlauf** in `SchemaV5`, wird geschlossen, mit `SchemaV6` erneut geöffnet und Feld für Feld gegen den Ausgangsbestand verglichen (Stammdaten, Ausgaben, Papierkorb, Grabsteine, Wiederholungsdaten, Installationszähler). Ein zweiter Öffnungszyklus belegt, dass wiederholtes Öffnen den Bestand nicht verändert (I-15). |

**Warum ein im Testlauf erzeugter Store zusätzlich zum eingecheckten Fixture.** Beide Prüfungen
stützen sich auf `SchemaV5FixtureDaten`. Läge nur die eingecheckte Datei zugrunde, könnte ein
künftiger Fehler im Generator unbemerkt bleiben; entstünde der Store nur im Testlauf, fehlte der
historische, unveränderliche Ausgangsstand, den ADR-003 §6 verlangt. Die beiden Suiten decken deshalb
bewusst dieselbe Migration aus zwei Richtungen ab.

**Bewusst nicht Teil von Schritt 3** (jeweils einem späteren Schritt der P9.1-Akzeptanzmatrix
zugeordnet): Ermittlung und Normalisierung der Standard-Zahlungsquelle samt
`standardZahlungsquelleSetzen(id:heute:)` (Schritt 4), sämtliche Logo-Dateioperationen, Bilddaten und
die Fallbackkette E-7 (Schritt 7) sowie die Erweiterung der Sicherungsdatei auf Formatversion 2 mit
`haendlerLogos` (Schritt 8).

**Richtigstellung zur Formatversion (Opus-Befund B-2).** Eine frühere Fassung dieses Abschnitts
behauptete, die Importprüfung der Händler-`standardKategorieID` könne zurückgestellt werden, weil
„bis Formatversion 2 keine exportierte Datei das Feld tragen kann". Das ist falsch:
`Haendler.encode(to:)` schreibt `standardKategorieID`, `symbol` und `logo` über `encodeIfPresent`
**unabhängig von der Formatversion**, `Zahlungsquelle.encode(to:)` schreibt `istStandard` sogar
bedingungslos. Eine heute erzeugte Datei der Formatversion 1 trägt die Felder also, sobald sie gesetzt
sind. Die Prüfung wurde deshalb in der Nachbesserung zu Schritt 3 **umgesetzt** statt zurückgestellt –
siehe die Testgruppen unten. Sie gehört in `ReferentielleValidierung` und nicht in eine
Wiederverwendung von `HaendlerRepository.speichern(...)`, weil `ImportSchreiber` die Händlerzeilen in
beiden Modi bewusst direkt über `schreibeFachfelder(_:_:)` schreibt und die Repository-Validierung
strukturell nicht durchläuft.

### Nachbesserung nach unabhängigem Opus-Review (`docs/reviews/p9-1-schritt-3-review.md`)

Der Review fand – anders als von CLAUDE.md §8 vorgesehen – erst **nach** dem Implementierungscommit
`4d96ea1` statt. Die bestätigten Erstbefunde wurden gebündelt behoben; die folgenden Testgruppen kamen
dabei hinzu.

| Testgruppe | Prüft |
|---|---|
| `ImportKonfliktAnwendungTests` (erweitert, **B-3**) | „Beide behalten" beim Händler: neue ID bei erhaltener Standardkategorie; Symbol-Fassung bleibt Symbol-Fassung (I-4); **vollständiger Logo-Deskriptor reist unverändert mit** (B-1); Standardkategorie, Logo und Archivierungsstatus gemeinsam. Bei der Zahlungsquelle: Duplikat ist nie Standard, während Name, Symbol, Sortierung und Archivierung korrekt mitreisen; eine unmarkierte Quelle bleibt unmarkiert. |
| `ReferentielleValidierungTests` (erweitert, **B-2**) | `standardKategorieID == nil` ist gültig; vorhandene Kategorie ist gültig; auch eine **archivierte** Kategorie ist ein gültiges Ziel (E-1); eine fehlende Kategorie wird abgelehnt und benennt Händler-ID, Anzeigename und fehlende ID; **mehrere** betroffene Händler werden vollständig aufgelistet, nicht nur der erste; die deutsche Meldung nennt die Händler namentlich. |
| `ImportOrchestrierungTests` (erweitert, **B-2**) | Die Prüfung greift in **beiden** Modi: `pruefeDateiReferenziell()` für „vollständig wiederherstellen" und `schreibplanFuerZusammenfuehren(...)` für den finalen Merge-Bestand. Zusätzlich: Eine lokal vorhandene Kategorie macht den eingehenden Händler gültig, obwohl die Datei sie nicht enthält; ein „beide behalten"-Duplikat mit hängender Standardkategorie wird ebenfalls abgelehnt. |
| `HaendlerRepositoryVertragsTests` (erweitert, **B-7**) | Dieselben gültigen und ungültigen Standardkategorie-Fälle wie in der Persistenzsuite, jetzt gegen `SpeicherFake`: Ablehnung einer unbekannten Kategorie, Annahme einer vorhandenen, Annahme ohne Kategorie, und die Ablehnung berührt den Installationszähler nicht. |
| `KategorieRepositoryVertragsTests` (erweitert, **B-7**) | Die neue Löschsperre auf Vertragsebene: Ein Händler mit dieser `standardKategorieID` sperrt das Löschen, nach dem Lösen des Verweises ist die Kategorie löschbar. |
| `HaendlerStandardkategorieUndLogoPersistenzTests` (erweitert, **B-6**, **B-7**) | Eine Zeile mit `symbol` **und** vollständigem Logo-Deskriptor wird als `HaendlerFehler.symbolUndLogoGleichzeitig` gemeldet (zweite Fehlerklasse neben der Mischform). `AusgabeErfassung.speichern(_:neuerHaendler:heute:)` mit unbekannter Standardkategorie hinterlässt **keine** Ausgabe, **keinen** Händler und **keine** Fortschreibung des Installationszählers; mit vorhandener Kategorie speichert derselbe Pfad beides gemeinsam; ohne Standardkategorie bleibt er unverändert. |
| `MigrationTests.swift`, T-44 (verschärft) | Der zweite Öffnungszyklus vergleicht nicht mehr fünf Zählwerte, sondern ein **vollständiges Domain-Wertabbild** aller zehn Entitätslisten plus Zähler und Geräte-ID. Da alle Domänentypen ihre Metadaten inklusive Revision tragen, fällt damit auch eine stille Metadaten-Fortschreibung beim Öffnen auf. |

**Vertragstreue zwischen den Implementierungen.** `SpeicherFake` trägt die beiden neuen Zusicherungen
seit der Nachbesserung mit (Validierung der Standardkategorie beim Speichern, Händler als
Verweisquelle beim Löschen einer Kategorie). Ohne diese Angleichung prüften die Vertragstests eine
Zusicherung, die nur die SwiftData-Umsetzung leistet – der Fake hätte jede beliebige Abweichung
durchgehen lassen.

**Offene P9.1-Geräteprüfungen nach Schritt 3:** unverändert G-0, G-3, G-4 und G-5 aus Schritt 2;
hinzu kommt der verbindliche Stopp B – die Migration wird vor Schritt 4 auf dem echten Gerät geprüft
(Übergang zur frischen P9.1-Installation, ab dann gilt I-15). Kein Gerätebuild im Rahmen von
Schritt 3.

## Testgruppen in P9.1 Schritt 4 (Standard-Zahlungsquelle)

Schritt 4 der P9.1-Akzeptanzmatrix setzt E-10 vollständig um: Ermittlung, Normalisierung, atomarer
Standardwechsel, Archivierungsfall, Import-Normalisierung, Kennzeichnung in der Verwaltung und
Vorbelegung in der Erfassung.

| Testgruppe | Prüft |
|---|---|
| `StandardZahlungsquelleTests` (**T-06**, **T-06a**) | Die reinen Regeln: genau eine markierte aktive Quelle; keine Markierung bei genau einer aktiven Quelle; keine aktive Quelle; mehrere aktive ohne Markierung; mehrere markierte deterministisch nach `sortierung` und danach UUID – **eingabereihenfolgeunabhängig**; markierte, aber archivierte Quelle ist nie wirksam. Normalisierung: mehrere Markierungen auf genau eine reduziert, Markierung an archivierter Quelle gelöscht, ohne aktiven Gewinner bleibt keine übrig, ein gültiger Bestand bleibt unangetastet, und die Normalisierung vergibt **nie** eine neue Markierung. Ein eigener Test belegt, dass `ermitteln(_:)` vor und nach der Normalisierung dasselbe liefert. |
| `ZahlungsquelleRepositoryVertragsTests` (erweitert) | Dieselben Zusicherungen gegen `SpeicherFake`: unbekannte und archivierte Ziel-ID abgelehnt; gültiger Wechsel und `id: nil`; `speichern(_:heute:)` kann die Markierung weder setzen noch löschen; Entarchivieren erzeugt keine zweite Markierung; `archivierenMitStandardwechsel(...)` archiviert und setzt gemeinsam um, lehnt sich selbst, Unbekanntes und Archiviertes als Nachfolge ab und lässt nach einer Ablehnung alles unverändert; ein Standardwechsel verändert keine bestehende `Ausgabe`. |
| `StandardZahlungsquellePersistenzTests` (**T-20**, **T-20a**, **T-21**) | Gegen echte SwiftData: nach jedem Wechsel höchstens eine aktive Markierung – geprüft über denselben **und** einen frischen `SwiftDataSpeicher`; erneutes Festlegen derselben Quelle ist ein No-op ohne neue Änderungskennung; unbekannte/archivierte Ziel-ID verändert nichts und hebt den Zähler nicht; ein injizierter Speicherfehler hinterlässt keinen Teilzustand (T-20). Jede bestehende `SDAusgabe` bleibt bei Standardwechsel **und** Archivierungswechsel unverändert, einschließlich einer Ausgabe ohne Zahlungsquelle (T-20a). Archivieren mit Umsetzung läuft in **genau einem** `sichernMitRollback()` (über `anzahlSpeichernAufrufe` gezählt) und rollt bei injiziertem Fehler beides gemeinsam zurück (T-21). Zwei weitere Tests belegen, dass weder ein reguläres `speichern` einer veralteten oder angemaßten Fassung noch ein Entarchivieren die Einzigkeit umgeht. |
| `StandardZahlungsquelleImportPersistenzTests` (**T-20b**) | Beide Importmodi normalisieren in derselben Transaktion: mehrere Markierungen der Datei, Markierung an archivierter Quelle, unveränderter Bestand ohne Normalisierungsbedarf. Merge: lokale Markierung gewinnt bzw. verliert je nach Vorrang. Ein injizierter Fehler rollt Import **und** Normalisierung gemeinsam zurück, geprüft über denselben und einen frischen Speicher. Ein eigener Test belegt, dass die entmarkierte Zeile eine **lokale** Änderungskennung oberhalb aller Dateirevisionen erhält, während die gewinnende Zeile unverändert die fremde Fassung bleibt. „Beide behalten": Das Duplikat bleibt unmarkiert, und die dadurch verworfene eingehende Markierung wird gesondert ausgewiesen. |
| `StandardZahlungsquelleUITests` (gezielt) | Kennzeichnung der einzigen aktiven Quelle ohne Markierung; Wahl und Wechsel in der Verwaltung; Archivieren der Standardquelle öffnet die Nachfolge-Auswahl **ohne Vorauswahl** (Bestätigen gesperrt), Abbrechen verändert nichts, nach der Wahl übernimmt die gewählte Quelle; Vorbelegung im Detailformular und in der Schnellerfassung, und ein späterer Standardwechsel ersetzt die Zahlungsquelle einer bestehenden Ausgabe nicht. |

**Übereinstimmung von Vorschau und Schreibvorgang.** Jeder Test, der einen Import erfolgreich
abschließt, vergleicht die vorab berechnete `StandardquellenWirkung` mit dem tatsächlich
gespeicherten Bestand: Die danach wirksame Standardquelle
muss `StandardZahlungsquelle.ermitteln(...)` über den gespeicherten Zeilen entsprechen, und jede als
verworfen angekündigte Markierung muss anschließend tatsächlich gelöscht sein. Das ist die
Testabsicherung dafür, dass Wirkungsübersicht und Schreibvorgang dieselben Regeln auf denselben
maßgeblichen Endbestand anwenden.

**Vertragstreue zwischen den Implementierungen.** `SpeicherFake` bildet alle drei Zusicherungen nach:
die Unveränderlichkeit von `istStandard` in `speichern(_:heute:)`, die Vorbedingungsprüfungen beider
neuen Verträge und – über einen gemeinsamen Schreibdurchlauf statt zweier getrennter Schritte – die
Vergabe genau **einer** neuen Änderungskennung für eine Quelle, die zugleich archiviert wird und ihre
Markierung verliert. Ohne diese Angleichung prüften die Vertragstests eine Zusicherung, die nur die
SwiftData-Umsetzung leistet.

**Zwischenzustand aus Schritt 4, aufgelöst in Schritt 5.** E-10 Punkt 1/2 („die Ersteinrichtung legt
„Bar" mit `istStandard = true` an, weitere Quellen ändern das nicht") galt bis Schritt 5 noch nicht:
In Schritt 4 legte die Ersteinrichtung noch keine markierte Quelle an. Seit Schritt 5 existiert „Bar"
bei jedem frischen Start bereits markiert – `testEinzigeZahlungsquelleIstAlsStandardGekennzeichnet`
und `testStandardquelleKannAusgewaehltUndGewechseltWerden` archivieren „Bar" deshalb zuerst über den
„keine verbleibt"-Fall der Nachfolgeentscheidung (neuer Helfer `archiviereBar(in:)`), bevor sie die
für „genau eine aktive Quelle ohne Markierung" bzw. „mehrere aktive Quellen ohne Markierung"
benötigte Ausgangslage herstellen – Details siehe „Testgruppen in P9.1 Schritt 5" unten.

**Nachgeforderte, dann zurückgestellte Absicherung (Opus-Befund B-6, historisch – siehe Korrektur
unten).** Dass der Abschnitt `import.standardquelle` in der Oberfläche tatsächlich vor „Fortfahren"
erscheint, prüfte zu diesem Zeitpunkt kein UI-Test – abgesichert war nur die Datenebene
(`StandardquellenWirkung`, elf Persistenztests). Ein solcher Test gehörte in den Import-Ablauf, dessen
UI-Abdeckung zu diesem Zeitpunkt durch D-8 (siehe oben) rot war, und lag zudem außerhalb der für
Schritt 4 vereinbarten UI-Testgrenze („nur Standardwahl, Archivierung und Erfassungsvorbelegung"). Er
wurde gemeinsam mit der Reparatur von D-8 eingeplant.

**Test ergänzt – B-6 unabhängig geprüft und abgeschlossen (`APPROVED`).** Neu:
`SicherungImportUITests.testStandardquellenAbschnittZeigtVerworfeneMarkierungUndKuenftigeStandardquelleVorBestaetigung`.
Legt über die reguläre Verwaltungs-UI zwei Zahlungsquellen an und markiert die erste als Standard,
importiert danach im Modus „zusammenführen" eine Datei mit einer neuen, ebenfalls markierten, aber
nachrangigen Quelle (dieselbe Konstellation wie
`StandardZahlungsquelleImportPersistenzTests.testMergeNormalisiert`) und weist **vor** jeder
Bestätigung nach: den Abschnitt `import.standardquelle`, die verworfene Quelle „Datei-Standard" und
die angekündigte künftige Standardquelle „Lokal-Standard" – jeweils über den Accessibility-Identifier
**und** die von `LabeledContent` kombinierte Beschriftung im selben Element, nicht über ein bloßes
appweites Namensvorkommen. Ein Abbruch danach hinterlässt keinen neuen Sicherungsstand.

Beim Präzisieren griff ein Scoping über den Container-Knoten von `import.standardquelle` ins Leere –
Ursache ist die oben („Ein Lazy-`Form`-Fallstrick und ein `Section`-Identifier-Fallstrick") bereits
dokumentierte Identifier-Vererbung auf jede Zeile der Section, hier zusätzlich mit dem
`ImportAnsicht`-Fundort ergänzt. Details, die daraus folgende Korrektur der ursprünglichen
B-6-Zurückstellung und der offene Nachprüfungsstatus stehen in
`docs/reviews/p9-1-schritt-4-review.md`, Abschnitt „Nachtrag" (Ergebnis: `APPROVED`, siehe dort).
Ausweich gegen den Fallstrick „Lists sind lazy" (siehe „Ein Lazy-`Form`-Fallstrick …" weiter oben sowie
den gleichnamigen Fallstrick-Absatz weiter oben, Abschnitt „Testgruppen in P9", für ein weiteres
Vorkommen): Zwei zusätzliche Zahlungsquellen schieben `verwaltung.sicherung.eintrag` unter den
sichtbaren Bereich, `oeffneSicherungen(_:)` scrollt seither bei Bedarf nach.

**Bewusst nicht Teil von Schritt 4** (jeweils einem späteren Schritt zugeordnet): die automatische
Anlage von „Bar" mit gesetzter Markierung und der Wegfall der Ersteinrichtung (Schritt 5), die
Händlerverwaltung (Schritt 6), Logos (Schritt 7) und die Sicherungs-Formatversion 2 (Schritt 8). Es
gibt weiterhin keinen Bestands-Backfill und keine weitere Schemaversion.

**Offene P9.1-Geräteprüfungen nach Schritt 4:** unverändert G-0, G-3, G-4 und G-5 aus Schritt 2 sowie
der Stopp B (Migration auf dem echten Gerät). **Stopp B wurde vom Benutzer ausdrücklich
zurückgestellt und ist mit Schritt 4 nicht nachgeholt** – Schritt 4 lief ausschließlich gegen
Simulator-Build und lokale Prüfkette, es gab keinen Gerätebuild. Die Prüfungen werden beim nächsten
gewünschten iPhone-Build gemeinsam mit dem Benutzer nachgeholt.

## Testgruppen in P9.1 Schritt 5 (Ersteinrichtung entfällt)

Schritt 5 setzt E-11 um: `AusgabenApp.initialisieren()` ruft `StammdatenEinrichtung.abschliessen(...)`
jetzt direkt mit der Zahlungsquelle „Bar" (`istStandard: true`) auf, bevor die Wurzelansicht
erscheint – der überspringbare Einrichtungsbildschirm (`EinrichtungAnsicht`, `EinrichtungUITests`)
entfällt vollständig. Gliedert sich laut Kurzplan (`docs/reviews/p9-1-schritt-5-kurzplan.md`) in
Paket A (Domain-/Persistenz-Erweiterung `ZahlungsquelleEingabe.istStandard`, bereits gegengeprüft
`APPROVED`, Commit `41be0c6`) und Paket B (App-Start-Umbau, Gegenstand dieser Sektion).

**Zwei-Phasen-Aufbau von `initialisieren()`.** Phase 1 baut Container, automatische Ersteinrichtung,
Wiederholungs-Objekte, Sicherungsverzeichnis und Repositories rein lokal auf – jeder Schritt kann
fehlschlagen, ohne dass etwas veröffentlicht wurde. Phase 2 (Zuweisung an `wiederholungsAusloeser`
und `repositories`, Start der beiden Hintergrund-`Task`s) enthält keine werfende Operation mehr und
läuft deshalb ohne dazwischenliegendes `await`. Eine zusätzliche Wiedereintritts-Sperre
(`initialisierungLaeuft`, synchron vor der ersten `await`-Stelle geprüft/gesetzt, per `defer`
zurückgesetzt) verhindert, dass ein während einer laufenden Unterbrechung eintreffender zweiter
Aufruf (Doppeltipp auf „Erneut versuchen") zwei parallele Durchläufe und damit zwei
Hintergrundläufe auslöst; die Retry-Schaltfläche ist zusätzlich UI-seitig deaktiviert, solange ein
Versuch läuft. Details und die korrigierte MainActor-Begründung (ein zweiter Aufruf kann während
einer Suspension eintreten, nicht davor) stehen als Codekommentar direkt bei `initialisieren()`.

Die frühere `let bestand = try await neueRepositories.kategorien.alle(...)`-Abfrage zur Ermittlung
von `erfordertEinrichtung` entfällt ersatzlos – mit garantiert nicht-leerem Kategorienbestand nach
der automatischen Ersteinrichtung ist sie überflüssig.

| Testgruppe | Prüft |
|---|---|
| `ErsteinrichtungAbschlussPersistenzTests` (erweitert, Paket A) | T-19-Anteile mit markierter „Bar"-Eingabe: atomarer Abschluss mit genau einem Speichervorgang, injizierter Fehler ohne Teilbestand und Wiederholung ohne Duplikat, No-op bei vorhandenem Bestand ohne Änderung einer bereits markierten Fremdquelle. **T-25 (neu, Paket B):** dieselbe No-op-Zusicherung über einen echten Neustart – dateibasierter Store, geschlossen und mit einem komplett frischen `SwiftDataSpeicher` erneut geöffnet. |
| `StammdatenEinrichtungTests` (erweitert, Paket A) | `istStandard` wird nur für Eingaben weitergereicht, die es ausdrücklich anfordern – bestehende Aufrufer ohne die Angabe bleiben unmarkiert. |
| `UpdateFaehigkeitTests` (erweitert Stopp E/B-3, **T-45**, **T-46**) | Ein direkt in `SchemaV6` aufgebauter Bestand (zwei Kategorien, zwei Zahlungsquellen mit einer markierten, ein Händler mit Standardkategorie **und einer echten, über `DateibasierterHaendlerLogoSpeicher` geschriebenen Logodatei in einem eigenen isolierten Basisverzeichnis**) wird geschlossen und erneut geöffnet; danach laufen alle zu diesem Zeitpunkt existierenden Startpfade (automatische Ersteinrichtung als No-op, Papierkorb-Bereinigung, Wiederholungslauf, **sowie – seit Schritt 8 tatsächlich produktiv verdrahtet – der P4-Logo-Abgleich `HaendlerLogoStartpruefung` und die anschließende Verwaisten-Bereinigung `HaendlerLogoBereinigung`, in derselben Reihenfolge wie `AusgabenApp.initialisieren()`**). Deskriptor und Logodatei werden vor und nach jedem Zyklus geprüft (bit-identisch, Datei bleibt vorhanden, Bereinigung entfernt nichts). T-45 vergleicht einen einzelnen Zyklus gegen die Ausgangslage, T-46 drei aufeinanderfolgende Zyklen gegen dieselbe Ausgangslage. T-44 (Migration `SchemaV5` → `SchemaV6`) existiert bereits seit Schritt 3 in `MigrationTests.swift` und wird hier nicht wiederholt. |
| `AppStartUITests` (neu, ersetzt `EinrichtungUITests`) | **T-36:** frischer Start ohne Einrichtungsbildschirm – Tab-Leiste erscheint direkt, Standardkategorien existieren, und der gemeinsame Helfer `pruefeGenauEineMarkierteBarZeile(in:)` belegt „genau eine Zahlungsquellen-Zeile mit Label exakt „Bar, Standard"" **und** „keine zusätzliche Zeile mit Label exakt „Bar"" (`app.buttons.matching(NSPredicate(label ==))`, nicht der `stammdaten.zahlungsquelle.standard`-Identifier – der bezeichnet nur das Badge, SwiftUI kombiniert Name und Badge zur ganzen Zeile). Beweist das nur für tatsächlich materialisierte Listenzeilen; eine Dublette außerhalb des sichtbaren Bereichs würde der exakte Label-Vergleich nicht erfassen. **Fehler-/Retry-Nachweis:** ein neues, ausschließlich mit `UI_TESTS_IN_MEMORY_SPEICHER=1` wirksames Launch-Flag `UI_TESTS_ERSTVERSUCH_EINRICHTUNG_SCHLAEGT_FEHL=1` lässt `AusgabenApp.wirfUITestFehlerFallsAngefordert(...)` **nach** der bereits erfolgreich abgeschlossenen Ersteinrichtung, unmittelbar vor der Veröffentlichung, einmalig einen festen Testfehler werfen (`@State`-Zähler `uiTestEinrichtungsfehlerBereitsAusgeloest` übersteht den Retry) – adressiert gezielt den zuvor ungeprüften „späten" Fehlerpfad. Der Test erwartet den Fehlerzustand (`initialisierung.fehler`), genau einen Tipp auf „Erneut versuchen" und danach denselben Nachweis wie T-36 – **kein** Nachweis der Wiedereintritts-Sperre selbst (`AusgabenModelContainer.erzeugeInMemory()` liefert je Aufruf einen frischen, leeren Container; ein Retry beginnt also mit leerem Bestand, eine Dublette aus dem ersten Versuch wäre über diesen Test gar nicht beobachtbar), keiner der Hintergrundlaufzahl und keiner des Bestandserhalts über einen Container-Neustart (dafür: Codeprüfung sowie T-25/T-45/T-46). |
| `StandardZahlungsquelleUITests` (angepasst) | `testEinzigeZahlungsquelleIstAlsStandardGekennzeichnet` und `testStandardquelleKannAusgewaehltUndGewechseltWerden` archivieren „Bar" zuerst (neuer Helfer `archiviereBar(in:)`, „keine verbleibt"-Fall der Nachfolgeentscheidung – der einzige über die reguläre UI erreichbare Weg zu einer unmarkierten Ausgangslage trotz automatisch angelegtem „Bar"), bevor sie wie zuvor prüfen. Fachliche Assertions unverändert. Die beiden übrigen Tests (`testArchivierenDerStandardquelleVerlangtEineNachfolgeentscheidung`, `testNeueErfassungWirdMitDerStandardquelleVorbelegt`) legen ihre Standardquelle explizit fest und benötigten keine Anpassung. |
| `SicherungImportUITests` (B-6-Fixture korrigiert) | `Testdateien.schreibeMarkierteNeueZahlungsquelleDatei(an:)` trägt jetzt `sortierung: 100` statt `1` – mit automatisch angelegtem „Bar" (sortierung 0) rückt „Lokal-Standard" auf sortierung 1 und hätte sonst mit der Fixture kollidiert; E-10 Regel 4 hätte den Gleichstand über die zur Testlaufzeit zufällige lokale UUID statt über die sortierung entschieden. Rollen-/Namens- und Abbruchassertions unverändert. |
| `UITestUnterstuetzung.starteAppNachEinrichtung(...)` | Bleibt als Alias auf `starteAppFrisch(...)` bestehen (keine Umbenennung der 67 bestehenden Aufrufstellen) – tippt nicht mehr auf einen entfallenen Überspringen-Button. |
| `WiederholungErzeugungAppStartUITests` (Kommentar korrigiert) | Unverändertes Testverhalten; der interne `abschliessen(...)`-Aufruf in `seedeWiederholungsTestserieFallsAngefordert(...)` ist seit Schritt 5 ein garantiertes No-op, da die automatische Ersteinrichtung bereits davor läuft. |

**Entfernt:** `Ausgaben/Einrichtung/EinrichtungAnsicht.swift`, `AusgabenUITests/EinrichtungUITests.swift`
sowie das nun ungenutzte Feld `AppRepositories.ersteinrichtungAbschluss` (einziger Konsument war die
entfallene Ansicht). Aus `Ausgaben/Localizable.xcstrings` entfernt: alle `einrichtung.*`- und
`fehler.einrichtung.*`-Schlüssel; neu: `initialisierung.erneut_versuchen`.

**Bewusst nicht Teil von Schritt 5:** Löschen der aktuellen iPhone-Installation (E-18, separater
Schritt beim nächsten Gerätebuild), Logo-/Backup-Änderungen (Schritt 7/8), Händlerverwaltung
(Schritt 6), jede Geräteprüfung (G-6/G-9), Vorziehen von Stopp B.

**Offene P9.1-Geräteprüfungen nach Schritt 5:** unverändert G-0, G-3, G-4, G-5 aus Schritt 2 sowie
Stopp B – weiterhin vom Benutzer zurückgestellt, nicht mit Schritt 5 nachgeholt. Neu hinzu: G-6
(frischer Start ohne Einrichtungsbildschirm) und G-9 (Update-Prüfung, I-15) folgen erst nach der
Geräteprüfung dieses Schritts.

## Testgruppen in P9.1 Schritt 6 (Händlerverwaltung ohne Logo)

Domäne, Persistenz und Repository-Vertrag für `Haendler` existierten bereits seit Schritt 3
(inkl. `HaendlerSpeichernFehler.standardKategorieUnbekannt`); Schritt 6 ergänzt ausschließlich die
UI (`HaendlerFormularAnsicht.swift`, `HaendlerDetailAnsicht.swift`, neue Section in
`VerwaltungAnsicht.swift`) sowie eine kleine reine Domänenfunktion.

| Testgruppe | Prüft |
|---|---|
| `HaendlerTests` (erweitert) | **I-2:** `Haendler.istSchnellzugriffsKandidat(standardKategorie:)` – reine, zustandslose Regel (nicht archiviert, Standardkategorie gesetzt/aufgelöst/nicht archiviert). Nimmt die bereits aufgelöste `Kategorie?` entgegen, prüft selbst keine Persistenz. |
| `HaendlerRepositoryPersistenzTests` (erweitert) | **T-15** gegen echten `SwiftDataSpeicher` (bislang nur als Vertragstest gegen `SpeicherFake` in `HaendlerRepositoryVertragsTests` belegt). **T-16:** Kandidatenfilter gegen echte Persistenz, vier Fälle (gültiger Kandidat, keine Standardkategorie, archivierte Standardkategorie, archivierter Händler trotz gültiger Kategorie). |
| `HaendlerStandardkategorieUndLogoPersistenzTests` (unverändert seit Schritt 3) | **T-14** (Standardkategorie-Änderung lässt jede bestehende `SDAusgabe`-Zeile unverändert, I-1) deckt denselben Sachverhalt wie T-38 bereits vollwertig auf Persistenzebene ab (Werte- **und** Metadatenvergleich, aktive **und** Papierkorb-Ausgabe). |
| `HaendlerUITests` (neu) | Anlegen mit/ohne Standardkategorie und Symbol; Standardkategorie ändern/entfernen; Symbol wählen/ändern; Archivieren/Entarchivieren inkl. „nur aktive anzeigen"-Filter; Abbrechen lässt den Zustand unverändert; leerer Name sperrt „Speichern". **T-38 (UI-Ergänzung zu T-14):** Ausgabe mit Kategorie „Lebensmittel" und neuem Händler „Netto" anlegen, danach dessen Standardkategorie auf „Freizeit" ändern, die Ausgabe erneut öffnen – die Kategoriezeile muss weiterhin „Lebensmittel" zeigen. Prüft dabei gezielt `kategoriePickerNachher.staticTexts["Lebensmittel"]` (auf das Picker-Element selbst beschränkt), nicht `.label`/`.value` des Pickers: Anders als bei der Zahlungsquelle (deren Wert direkt ins kombinierte Label einfließt) hängt SwiftUI den aktuell gewählten Kategorienamen der mit `Label(_:systemImage:)` gebauten `erfassung.detail.kategorie`-Zeile als eigenständiges `StaticText`-Kind an, nicht ins Label/Value des Picker-Buttons selbst – ein reiner `.label`/`.value`-Vergleich läuft dort ins Leere, unabhängig vom tatsächlichen Auswahlzustand (vorbestehende Eigenheit dieser Picker-Zeile, keine Schritt-6-Besonderheit). |

**Zwischenzeitlich gefundener und behobener Fehler (während der Entwicklung von T-38):**
`HaendlerFormularAnsicht` erhielt die Standardkategorien-Liste ursprünglich als vom Aufrufer
(`HaendlerDetailAnsicht`) vorgeladenen `let`-Parameter. Reproduzierbar leer, wenn das Bearbeiten-Formular
für einen Händler geöffnet wurde, der kurz zuvor auf einem *anderen* Bildschirm (hier: über die
Erfassung per Freitext) angelegt worden war – der eigene, unabhängige Ladevorgang des Aufrufers
(`HaendlerDetailAnsicht.kategorienLaden()`) hatte zu diesem Zeitpunkt noch nicht abgeschlossen, und
der als `let` übergebene Schnappschuss blieb dauerhaft leer. Behoben, indem `HaendlerFormularAnsicht`
die Kategorienliste über einen eigenen `.task` selbst lädt (`repositories: AppRepositories` statt
vorgeladenem Array) – unabhängig vom Ladezustand des Aufrufers. Zusätzlich wurde die
Standardkategorie-Auswahl von einer gepushten `.pickerStyle(.navigationLink)`-Liste auf
`.pickerStyle(.inline)` umgestellt (alle ~8 Optionen direkt im Formular sichtbar, kein separater,
für die Diagnose zusätzlich verwirrender Bildschirm).

**Regressionsnachweis:** Domäne/Persistenz – gezieltes Protokoll über `HaendlerTests`,
`HaendlerRepositoryVertragsTests`, `HaendlerRepositoryPersistenzTests`,
`HaendlerStandardkategorieUndLogoPersistenzTests`: **51 Tests in 4 Suiten grün** (davon 7
tatsächlich neu für Schritt 6 – 5 in `HaendlerTests`, 2 in `HaendlerRepositoryPersistenzTests`; der
Rest sind unverändert mitgelaufene Bestandstests). `HaendlerUITests` isoliert 8/8 grün.
Batch-Regression der von der neuen Händler-Section in `VerwaltungAnsicht.swift` potenziell
betroffenen Nachbar-Klassen (`VerwaltungUITests`, `StandardZahlungsquelleUITests`,
`SicherungImportUITests`, `RegelnUITests`, `PapierkorbUITests`, `ErfassungDetailUITests`) grün bis
auf zwei Fälle in `RegelnUITests`. `RegelnUITests.swift` ist seit dem Schritt-5-Abschlusscommit
(`420f9f5`) unverändert (`git diff 420f9f5 -- AusgabenUITests/RegelnUITests.swift` liefert keinen
Diff) – beide Fälle sind damit keine Schritt-6-Codeänderung, aber getrennt zu bewerten:

- `testVergangeneTermineNacherzeugenErstelltTatsaechlichAusgabenInDerVergangenheit` ist der bereits
  in Schritt 5 diagnostizierte, vorbestehende, kalenderdatumsabhängige Fehlschlag (Filter „Aktueller
  Monat" verdeckt eine im Vormonat nacherzeugte Ausgabe). Im Batch-Lauf erneut aufgetreten, Ursache
  bereits an anderer Stelle belegt.
- `testPausierenGefolgtVonFortsetzenBleibtNachErneutemLadenLadefaehig` schlug im Batch-Lauf fehl.
  Ein früherer, fälschlich als „isoliert" bezeichneter Nachweis zeigte in Wahrheit den vollständigen
  Zwölf-Test-Lauf der Klasse, nicht den einzelnen Test – kein gültiger Isolationsnachweis. Ein
  danach mit vollständig neu erzeugtem Testprodukt (DerivedData gelöscht, `build-for-testing` neu)
  und `test-without-building` seriell **ausschließlich für diesen einen Test** durchgeführter Lauf
  gegen denselben Commit war **grün, Exit 0**
  (`docs/reviews/p9-1-schritt-6-nachtrag-logs/regeln-pausieren-einzeltest-isoliert-gruen.log`). Der
  Fehlschlag im parallelen Batch ist damit auf dem aktuellen Stand isoliert nicht reproduzierbar –
  eine konkrete Ursache (Testreihenfolge, Ressourcenlage der parallelen Simulator-Klone o. Ä.) ist
  **nicht belegt**, nur die Nichtreproduzierbarkeit in Isolation.

Beide Fälle als Folgearbeit dokumentiert, nicht in Schritt 6 behoben (P8-Testlogik bzw. ungeklärte
Batch-Ursache, außerhalb des freigegebenen Scopes).

## Testgruppen in P9.1 Schritt 7 (Händlerlogos)

Schritt 7 legt erstmals **Nutzlast außerhalb der Datenbank** an. Der Prüfschwerpunkt liegt deshalb
nicht auf der Oberfläche, sondern auf dem tatsächlichen Dateisystemzustand: welche Datei nach welcher
Operation in welchem der drei Verzeichnisse liegt und ob ihr Inhalt zur Prüfsumme passt.

| Testgruppe | Prüft |
|---|---|
| `HaendlerLogoSpeicherTests` (neu, Domäne) | Der dateibasierte Speicher gegen ein **echtes** temporäres Verzeichnis: schreiben/lesen/ersetzen/entfernen (letzteres idempotent); Deskriptor passt bit-genau zu den Bytes; fehlende Datei → `.fehlt` und `LogoDateiFehler.dateiFehlt`; nachträglich veränderte Datei **gleicher Länge** → `.pruefsummeAbweichend`; 256 KB exakt zulässig, ein Byte mehr abgelehnt **ohne** Dateispur; abweichende Kantenlänge abgelehnt; **atomarer Erhalt**: bei schreibgeschütztem Live-Verzeichnis schlägt der Ersatz fehl und die alte Datei bleibt bit-identisch und prüfsummenrichtig; `bereitstellen(_:)` schreibt nur nach `.eingehend/` und sammelt **alle** Fehler (Prüfsumme, Größe, Format) statt beim ersten abzubrechen, ohne halbe Dateien zu hinterlassen; `uebernehmen(haendlerIDs:)` übernimmt genau die genannten IDs und verwirft die übrigen (E-8: keine stille Verliererdatei); Zurückstellen **verschiebt** statt zu löschen und überschreibt einen älteren Rückstellbestand nicht; nur reguläre `<UUID>.jpg`-Dateien direkt im Live-Verzeichnis zählen (Fremddateien, Unterverzeichnisse, `.eingehend/`, `.vorherig/` nicht). |
| `LogoZuschnittTests` (neu, Domäne) | Die reine Zuschnittsmathematik (R-6): Ausgangszustand ist das zentrierte größtmögliche Quadrat – geprüft für Quer-, Hoch- und quadratisches Format; das Ergebnis liegt bei **jeder** Kombination aus Zoom und (auch absurdem) Versatz vollständig im Bild und bleibt quadratisch; Verschieben wirkt gegenläufig auf den Ausschnitt; Begrenzung an **allen vier** Rändern exakt bündig; in der kürzeren Richtung gibt es bei Mindestzoom keinen Spielraum; Zoom auf [1, 4] begrenzt inkl. `NaN`; Unterschreiten des Mindestzooms ist wirkungslos; Zoom verkleinert proportional; leeres Bild/leerer Rahmen liefert `.zero` statt einer Division durch null. |
| `LogoKompressionTests` (neu, Domäne) | Die Qualitätskaskade – geprüft wird **die Anzahl und Reihenfolge der Kodierversuche**, nicht nur die Ausgabegröße: 0,8 reicht → genau ein Aufruf; exakt 256 KB → ebenfalls nur ein Aufruf (Grenze als „mehr als" gelesen); ein Byte darüber → genau ein zweiter Versuch mit 0,6; beide zu groß → Ablehnung **ohne** dritten Versuch; Kodierfehler in Stufe 1 verhindert Stufe 2; deutsche Fehlermeldung benennt Ist- und Grenzwert. |
| `HaendlerAnzeigeTests` / `HaendlerLogoDeskriptorTests` (neu, Domäne) | Die Fallbackkette E-7 vollständig ausgeprägt (gültiges Logo → Logo; jeder unbrauchbare Befund → Symbol, sonst `storefront`; kein Befund → nie Logo) und der sichtbare Zustand „Logo nicht lesbar"; ausdrücklich mitgeprüft, dass der Deskriptor dabei **unverändert** bleibt (I-7). Prüfsumme gegen den bekannten SHA-256-Wert der leeren Byte-Folge; Deskriptor erkennt abweichende Bytes auch bei **gleicher Länge**. |
| `HaendlerLogoBereinigungPersistenzTests` (neu, Persistenz) | **T-33** gegen echten `SwiftDataSpeicher` **und** echten Dateispeicher: Nur Dateien ohne Händlerzeile werden entfernt; ein archivierter Händler behält sein Logo; ein Deskriptor ohne Datei wird nie angetastet; eine bereitgestellte Datei ohne Händlerzeile überlebt die Bereinigung (läse sie das Arbeitsverzeichnis mit, würde sie genau hier einen laufenden Import beschädigen); solange ein Rückstellbestand existiert, wird gar nicht bereinigt; nach dessen Abschluss bereinigt derselbe Aufruf wieder regulär. Zusätzlich: Namens- und Standardkategorieänderung lassen Deskriptor **und** Datei unverändert; I-4 bleibt durchgesetzt. |
| `HaendlerLogoUITests` (neu, XCUITest) | Logo wählen ersetzt das Symbol (I-4) und ist prüfsummenrichtig lesbar; das Logo überlebt eine Namensänderung; **Abbrechen im Zuschnitt** lässt Symbol und Deskriptorzustand unverändert; „Logo entfernen" führt auf das Ersatzsymbol und gibt die zuvor gesperrte Symbolauswahl wieder frei (Auflösung des Schritt-6-Zwischenzustands); die Verwaltungsliste bleibt nach dem Logowechsel unverändert bedienbar. |

**Testhook und seine Grenzen.** `PhotosPicker` und echte Kneif-/Ziehgesten sind nicht zuverlässig
automatisierbar. Statt sie mit Sleeps, Doppel-Taps, privaten APIs oder vorgetäuschten Berechtigungen
zu umgehen, ersetzt `UI_TESTS_LOGO_TESTBILD` – nur gemeinsam mit `UI_TESTS_IN_MEMORY_SPEICHER`
wirksam – **ausschließlich die Bildquelle**: Ein vom Testlauf erzeugtes, bewusst nicht quadratisches
PNG wird direkt eingelesen. Zuschnittsberechnung, Aufbereitung (512er-JPEG, Qualitätskaskade) und
`HaendlerLogoSpeicher` laufen unverändert echt; der Hook täuscht keine Berechtigung vor und umgeht
keine Prüfung. Die Logodateien liegen im UI-Test in einem eigenen temporären Verzeichnis, nicht in
`Application Support/`.

**Bekannte Grenze der automatisierten Prüfung.** Die Dateischutzklasse `.complete` (ADR-008 §4.3)
ist eine iOS-Eigenschaft; auf macOS, wo die SwiftPM-Tests laufen, lehnt Foundation sowohl die
Schreiboption `.completeFileProtection` als auch das Verzeichnisattribut `.protectionKey` ab
(`NSCocoaErrorDomain` 513), weshalb beide dort entfallen. **Die Schutzklasse selbst ist damit nicht
durch einen automatisierten Test belegt** – nur der Produktivpfad iOS setzt sie. Die Atomarität des
Austauschs gilt auf beiden Plattformen und wird auf beiden geprüft.

**Ausdrücklich offen: G-1 und G-2.** Dass der `PhotosPicker` ohne Berechtigungsdialog öffnet und
kein Eintrag unter Einstellungen → Datenschutz → Fotos entsteht (G-1) sowie die tatsächliche
Gestenbedienung des Zuschnitts (G-2) sind Geräteprüfungen. Sie wurden **nicht** ausgeführt und
bleiben offen; kein Testnachweis dieses Schritts behauptet etwas anderes.

## Testgruppen in P9.1 Schritt 8 (Sicherung mit Händlerlogos)

Schritt 8 verbindet zwei Bereiche mit unterschiedlichen Garantien: die atomare Datenbanktransaktion
und das Dateisystem. Der Prüfschwerpunkt liegt deshalb auf den **Abbruchpunkten** – was gilt vor dem
Commit, was danach, und was ein erneuter Import daraus macht.

| Testgruppe | Prüft |
|---|---|
| `SicherungsDateiFormatVersion2Tests` (neu, Domäne, **T-22**, **T-29**) | `aktuelleFormatVersion == 2`; Codable-Rundlauf mit mehreren Logos (Bytes bit-genau) und mit leerer Logoliste. **T-22 gegen echten JSON-Text**, nicht gegen den heutigen Encoder: eine Formatversion-1-Datei **ohne** das Feld `haendlerLogos` bleibt vollständig lesbar (ein Rundlauf könnte das gar nicht belegen, weil er das Feld immer mitschreibt), ebenso eine Format-1-Datei mit Händlern – diese werden ohne Standardkategorie, Symbol und Logo gelesen. Eine Format-2-Datei mit ausdrücklich leerer Liste ist gültig; Formatversion 3 wird sowohl vom Decoder als auch von `ImportOrchestrierung` eigenständig abgelehnt. |
| `HaendlerLogoImportPruefungTests` (neu, Domäne) | Die Eingangsprüfung je Eintrag, jeweils mit **beiden** Aussagen (nicht bereitgestellt **und** richtig gemeldet): leere Liste; gültiger Eintrag; doppelter Eintrag je Händler-ID (beide verworfen, einmal gemeldet); Logo zu einem der Datei unbekannten Händler; ungültiges Base64; falsches Format; falsche Kantenlänge; Dateigrenze (ein Byte darüber abgelehnt, exakt an der Grenze angenommen); falscher SHA-256 bei passender Länge; mehrere fehlerhafte Einträge blockieren die gültigen nicht. |
| `HaendlerLogoImportPersistenzTests` (neu, Persistenz, **T-23**, **T-24**, **T-24a**, **T-24b**, **T-32**) | Der Vier-Phasen-Ablauf gegen **echte** Datenbank (`SwiftDataSpeicher`, echter `ImportSchreiber`) und **echtes** Dateisystem, je Fall getrennt geprüft für Dateisystemzustand, Datenbankzustand, Bericht und Reparaturwirkung. Siehe Tabelle unten. |

### Die Abbruchpunkte im Einzelnen

| Fall | Nachweis |
|---|---|
| **T-23** Rundlauf in leere Installation | Quelle mit einer echten Kategorie, einem Logo-Händler **mit auf diese Kategorie zeigender `standardKategorieID`** und einem Symbol-Händler; Export über echtes JSON eingelesen; danach Kategorie identisch vorhanden, Standardkategorie-Zuordnung erhalten, Deskriptor identisch, Logodatei **bit-identisch**, Befund `.gueltig`, Symbol-Händler ohne Datei. Zusätzlich: eine Sicherung ganz ohne Logos erzeugt keine Datei. |
| **T-24** nicht schreibbares Logoverzeichnis | Basisverzeichnis des Ziels auf `0555`: Der Datenbestand ist danach **vollständig** (beide Händler samt Deskriptor), und **beide** Händler erscheinen im Bericht – nicht nur der erste. |
| **T-24** einzelner beschädigter Eintrag | Ein Base64-Feld der Datei zerstört: Der übrige Logo-Bestand wird live, der beschädigte Eintrag erscheint als `.ungueltigeDaten` **und** als Lücke `.dateiFehlt`, und `.vorherig/` bleibt mit dem alten Bild tatsächlich erhalten (Dateiinhalt verglichen). |
| Vollerfolg | `.vorherig/` wird erst dann entfernt – vorher geprüft, dass das Verzeichnis nicht mehr existiert. |
| **T-24a** Reparatur | Erster Import unter Schreibschutz scheitert für alle Logos; nach Aufheben des Schutzes stellt **derselbe** Import alle Dateien vollständig her. Zweiter Fall: eine gelöschte und eine (bei gleicher Länge) beschädigte Live-Datei – der Zwischenzustand `.pruefsummeAbweichend` wird ausdrücklich festgestellt – werden durch den erneuten Import wiederhergestellt. |
| **T-24b** Abbruch vor dem Commit | Datenbankschreiben wirft: Der Fehler wird durchgereicht, die Zielinstallation behält Händlerzahl, Deskriptor und Live-Datei bit-genau, `.eingehend/` existiert nicht mehr und `.vorherig/` wurde nie angelegt. |
| **T-32** Merge, eingehender Gewinner | Übernommene Revision und Logo-Prüfsumme stammen von der eingehenden Fassung, die Live-Datei trägt deren Bytes, Befund `.gueltig`. |
| **T-32** Merge, lokaler Gewinner | Deskriptor und Datei bleiben lokal unverändert; `uebernommen == 0`; die Verliererbytes hinterlassen **keine** Live-Datei und kein Arbeitsverzeichnis. |
| Merge allgemein | Das Live-Verzeichnis wird beim Zusammenführen **nicht** zurückgestellt; unbeteiligte lokale Logos bleiben unangetastet. |
| Unbekannter Händler / doppelter Eintrag | Beide werden gemeldet und erzeugen **keine** Live-Datei. |
| Export-Bericht | Eine fehlende und eine prüfsummenfalsche Logodatei werden je namentlich gemeldet, während der übrige Bestand vollständig gesichert wird. |

**Warum die Merge-Tests die Revision der eingehenden Fassung selbst setzen:**
`HaendlerRepository.speichern(...)` vergibt die Änderungskennung nach ADR-009 §4.3 selbst, eine im
Test vorgegebene Revision überlebt das Speichern also nicht. Die eingehende Fassung wird deshalb
nach dem Export gezielt auf eine höhere bzw. niedrigere Revision **derselben** `geraeteID` gesetzt –
so entscheidet `vorrang(lokal:eingehend:)` ausschließlich über die Revision, und es entsteht kein
Konflikt, der eine Entscheidung verlangte.

**Fehlerinjektion ohne Produktionsschalter:** Die erzwungenen Fehler sind echte
Dateisystemzustände (`chmod 0555` auf das Basisverzeichnis, gelöschte oder überschriebene
Live-Dateien) bzw. eine tatsächlich beschädigte Sicherungsdatei. Der einzige Test-Sonderweg ist der
über eine Closure eingeschleuste Datenbankfehler in T-24b – genau die Stelle, deren Verhalten geprüft
werden soll.

**Abschlusskorrektur: die übrigen Erstbefunde des Opus-Reviews.** B-8, B-9, B-10 und B-13 waren
zunächst pauschal als Folgearbeit zurückgestellt. Das war falsch – CLAUDE.md §8 erlaubt das nur für
neue Befunde der **Nachprüfung**, nicht für Befunde des ersten vollständigen Reviews. Sie wurden
deshalb in einer zweiten gebündelten Runde bearbeitet:

| Testgruppe | Prüft |
|---|---|
| `HaendlerLogoStartpruefungTests` (neu, Persistenz, **B-13**, **B-8**, **B-10**) | Der P4-Abgleich beim App-Start und der Lebenszyklus des zurückgestellten Bildbestands gegen echte Datenbank und echtes Dateisystem, je Fall getrennt für Live-Verzeichnis, `.vorherig/` und Datenbank: vollständiger Bestand erfordert keinen Hinweis; ein nach dem Datenbank-Commit abgebrochener Import wird beim Start **namentlich und je Ursache** benannt (`.dateiFehlt` gegenüber `.pruefsummeAbweichend`), ohne einen Deskriptor anzutasten (I-7); Start- und Phase-4-Logik liefern nachweislich dasselbe Ergebnis; ein archivierter Händler wird mitgeprüft; ein nicht mehr benötigter Rückstellbestand wird entfernt; eine bestehende Lücke hält ihn und meldet ihn; nach der Reparatur gibt der nächste Start die Verwaisten-Bereinigung wieder frei; der Kollisionspfad erhält **beide** Stände; nicht kollidierende Dateien wandern weiterhin vollständig; ein leeres Live-Verzeichnis erzeugt keinen leeren Rückweg. |
| `HaendlerLogoImportPersistenzTests` (erweitert, **B-5**) | Neu `testZurueckstellenFehlschlagIstEigenerZustand`: Bei tatsächlich vorhandenem Live-Bestand und schreibgeschütztem Basisverzeichnis erscheint der Fehlschlag als eigener Berichtszustand und **nicht** als Meldung je Händler; der Datenbestand bleibt vollständig und die alte Live-Datei unverändert. |
| `SicherungImportUITests` (erweitert, **B-13**) | Die sichtbare Hälfte: Bei einer Lücke benennt die Sicherungsansicht den betroffenen Händler **mit Namen** und lässt den Hinweis ausblenden; ohne Lücke bleibt der Abschnitt unsichtbar und der Ablauf unverändert. |

**Warum ein Bestandstest dabei angepasst wurde.** `testKeineMehrfachmeldungJeUrsache` erwartete
`zurueckstellenFehlgeschlagen == true`. Das Ziel dieses Tests hat aber gar keine eigenen Logodateien;
der frühere Fehlschlag entstand allein daraus, dass das alte Verfahren das **gesamte** Verzeichnis
verschieben wollte und dafür Schreibrechte im übergeordneten Verzeichnis brauchte. Die Zusicherung
beschrieb damit ein Implementierungsartefakt, nicht das gewollte Verhalten. Sie wurde präzisiert
(nichts zurückzustellen ⇒ kein Fehlschlag), und der Zustand selbst erhielt einen eigenen, strengeren
Test. Das ist eine Korrektur der Zusicherung, keine Abschwächung: Der geprüfte Fall ist danach
**enger** beschrieben als vorher.

**Testhook `UI_TESTS_LOGO_LUECKE`.** Legt beim Start einen Händler mit Logo-Deskriptor ohne
zugehörige Datei an – aus einem UI-Test sonst nicht herstellbar, weil das Logo-Verzeichnis im
Sandkasten der App unter einem zufälligen Namen liegt. Er schreibt ausschließlich über den echten
Repository-Vertrag, umgeht keine Prüfung und ersetzt keine Logik; die Startprüfung selbst läuft
unverändert.

**Verbleibende Folgearbeit.** Nur noch **Nachprüfungsbefunde** – kein Befund des ersten
vollständigen Reviews ist mehr offen: N-1 (im Zweig `abgleichNichtMoeglich` fehlen die
Händlernamen), N-3 (theoretische Berichtsinkonsistenz bei doppeltem Eintrag mit identischen Bytes),
**N-4** (der Startlauf liest und hasht bei jedem Start jede Logodatei – am weichen E-5-Budget bis zu
~77 MB; er blockiert nichts und verletzt kein beziffertes Budget, K14 betrifft das
Auswertungsaggregat, aber die Last ist neu; naheliegend wäre, vor dem Hashen die Dateigröße gegen
`byteGroesse` zu prüfen) und das Aufräumen des dritten Kollisionsfalls aus **N-5** (eine Live-Datei,
deren Händlerzeile weiterexistiert, aber keinen Logo-Deskriptor mehr trägt, bleibt liegen – folgenlos,
weil kein Codepfad eine Datei ohne Deskriptor liest). Dazu die vorbestehende Bildvorschau im
Konfliktdialog (E-8). Für angeheftete Vor-Import-Stände nennt ADR-007 §4.6b eine konkrete Grenze und
einen konkreten Auslöser für die erneute Bewertung. Vollständige Liste:
`docs/reviews/p9-1-schritt-8-review.md`.

**Ausdrücklich offen: G-7 und damit Stopp C.** Der vollständige Sicherungs- und
Wiederherstellungsweg am echten Gerät (Sicherung erzeugen, App löschen, neu installieren,
wiederherstellen, alle Logos zurück) wurde **nicht** ausgeführt. Stopp C ist damit **nicht
bestanden**; kein Nachweis dieses Schritts behauptet etwas anderes.

## Testgruppen in P9.1 Schritt 9 (Händler-Schnellzugriffe)

Schritt 9 ergänzt die Erfassung um eine zweite, eigene Schnellzugriffszeile für Händler (E-12, S-3).
Der Prüfschwerpunkt liegt auf der Kandidatenregel (I-2), dem deterministischen Tie-Break und dem
Nachweis, dass die neue Zeile weder die bestehenden Kategorie-Schnellaktionen verdrängt noch einen
Händler ohne bewussten Tap zuordnet (I-3, K12).

| Testgruppe | Prüft |
|---|---|
| `SchnellhaendlerTests` (neu, Domäne, **T-01** bis **T-05**) | `Schnellhaendler.auswahl(...)`: leere Menge, ein Kandidat, mehr Kandidaten als die vier Plätze (`standardMaxAnzahl`); ein Händler ohne Standardkategorie, mit archivierter Standardkategorie, mit einer in `kategorienNachID` fehlenden (z. B. gelöschten) Standardkategorie sowie ein archivierter Händler sind je für sich nie Kandidat; deterministischer Tie-Break über Nutzung → `Haendler.normalisiert(anzeigename)` (inkl. Groß-/Kleinschreibung und Diakritika) → `metadaten.id.uuidString`. Die UUID-Gleichstandsstufe verwendet zwei **feste**, nicht zufällige IDs (`festeIDNiedriger`/`festeIDHoeher`) und prüft die erwartete Reihenfolge direkt, statt sie aus dem Ergebnis selbst herzuleiten – jeder einzelne Testfall läuft dabei genau einmal im selben Prozess, keiner behauptet für sich, mehrere Prozessläufe auszuführen. |
| `AusgabenNutzungszaehlerTests` (erweitert, **T-07**) | `zaehleHaendlerNutzung(_:)`: zählt Treffer je Händler-ID korrekt; eine leere Ausgabenliste liefert eine leere Zählung; Ausgaben ohne Händler (`haendlerID == nil`) erzeugen **keinen** Eintrag, auch nicht unter einem `nil`-Schlüssel. |
| `ErfassungUITests` (erweitert, **T-37**) | `testHaendlerSchnellzugriffErscheintUndSpeichertHaendlerKategorieUndStandardquelle`: Händler mit Standardkategorie anlegen, Schnellzugriff erscheint mit eigener Beschriftung, ein Tap speichert **genau eine** Ausgabe (Listenzeilenzahl geprüft) mit dem eingegebenen Betrag, dem angetippten Händler, dessen Standardkategorie und der wirksamen Standard-Zahlungsquelle („Bar“). `testHaendlerzeileVerdraengtKategorieSchnellaktionenNicht`: die Trefferzahl der Kategorie-Schnellaktionen (`erfassung.schnellkategorie.*`) ist mit und ohne sichtbare Händlerzeile identisch (E-12) – relativ verglichen, nicht gegen eine hartkodierte absolute Zahl. `testKategorieSchnellaktionSetztKeinenHaendlerTrotzSichtbarerHaendlerzeile`: ein Tap auf eine Kategorie-Schnellaktion ordnet trotz sichtbarer Händlerzeile keinen Händler zu (K12-Regressionsschutz zu I-3). |

**T-05 über unabhängige Prozesse.** Die Akzeptanzmatrix verlangt für T-05 ausdrücklich, dass der
Tie-Break „über mehrere Prozessläufe deterministisch“ ist. Da `SchnellhaendlerTests` feste IDs
verwendet (siehe oben), lässt sich das direkt nachweisen, statt es innerhalb eines einzelnen
Testfalls zu behaupten: `swift test -Xswiftc -warnings-as-errors --no-parallel --filter
"Schnellhaendler"` wurde als zwei **separat gestartete** Prozesse (zwei eigene Kommandoaufrufe,
nicht zwei Funktionsaufrufe im selben Prozess) mit identischer Eingabe ausgeführt. Beide Läufe
liefern 13/13 grüne Tests in identischer Reihenfolge und identischem Ergebnis für den
UUID-Tie-Break-Test; vollständige Logs unter
`docs/reviews/p9-1-schritt-9-nachtrag-logs/schnellhaendler-t05-prozesslauf-1.log` und
`...-prozesslauf-2.log`.

**T-16 nicht dupliziert.** Der Kandidatenfilter gegen echte Persistenz (archivierte Kategorie/Händler)
ist bereits durch `HaendlerRepositoryPersistenzTests.testSchnellzugriffsKandidatenfilterGegenPersistenz`
(Schritt 6) abgedeckt – Schritt 9 verwendet dieselbe Regel (`Haendler.istSchnellzugriffsKandidat`)
unverändert und eröffnet dafür keinen neuen, ungeprüften Pfad.

**T-17 strukturell belegt.** Der bestehende `schnellkategorieAntippen`-Pfad (`ErfassungAnsicht`)
konstruiert weiterhin keine Händlerreferenz; `schnellhaendlerAntippen(_:)` ist der einzige neue
Schreibpfad mit Händlerbezug und wird ausschließlich durch einen Tap auf den jeweiligen
Schnellzugriff selbst ausgelöst. `testKategorieSchnellaktionSetztKeinenHaendlerTrotzSichtbarerHaendlerzeile`
belegt das zusätzlich am UI-Verhalten.

**Risikobasierte Regressionsprüfung.** Neben den neuen Tests wurden gezielt `ErfassungUITests`
(vollständig, direkt betroffen), `ErfassungDetailUITests` (unmittelbarer Nachbar desselben
Formularpfads) und `HaendlerUITests` (unmittelbar berührte Händlerverwaltung) erneut ausgeführt.
Andere UI-Testklassen wurden nicht pauschal wiederholt, da Schritt 9 weder deren Ansichten noch
deren Datenpfade ändert.

## Testgruppen in P9.1 Schritt 10 (Händlerauswertung und Übersicht)

Schritt 10 ergänzt die Umschaltung „Kategorien | Händler“ in den Auswertungen (S-9, E-13) und den
Händlernamen als primären Text in der Übersicht „Jüngste Ausgaben“ (S-8, E-14). Stopp D (K14) verfehlte
den 250-ms-Zielwert bei der ersten Integration (261,275 ms Median) und erforderte ein separat
diagnostiziertes und freigegebenes Performance-Nachbesserungsbündel, bevor der Schritt committet werden
durfte – vollständige Diagnose (zwei Runden, D-1 bis D-5 sowie die Zerlegungen D1-a bis D1-f und D2-a
bis D2-d) und die daraus abgeleitete Entscheidung stehen in `docs/reviews/p9-1-schritt-10-replan.md`;
dieser Abschnitt dokumentiert nur das Testergebnis nach der Nachbesserung, nicht die Diagnose selbst.

| Testgruppe | Prüft |
|---|---|
| `AuswertungTests` (Domäne, erweitert, **T-09, T-10, T-26, T-27**) | `Auswertung.verteilungNachHaendler(_:)`: leere Menge liefert leere Verteilung; „Ohne Händler“ (`haendlerID == nil`) bleibt als eigener Posten auch neben einem summenstärkeren echten Händler erhalten; Summenkontrolle gegen `gesamtsummeCent`; deterministischer Tie-Break nach `haendlerID?.uuidString` bei Summengleichstand (`nil` sortiert vor jeder UUID). `Auswertung.topNMitRest(_:n:summeCent:)`: `n` größer als die Anzahl und `n` gleich der Anzahl liefern beide ausschließlich Einzelposten ohne „Weitere“; `n == 0` fasst eine nichtleere Eingabe vollständig in „Weitere“ zusammen, eine leere Eingabe bleibt `[]`; Gleichstand an der Top-N-Grenze folgt der bereits deterministisch sortierten Eingabe; Summenkontrolle über mehrere `n`-Werte mit festem Seed (`SplitMix64`). |
| `AuswertungTests` (Domäne, Stopp-D-Nachbesserung, Regressionsschutz für die Gruppierungsumstellung) | `monatsverlauf`/`tagesansicht` wurden von `O(Monate × n)`/`O(Tage × n)` auf je einen `Dictionary`-Gruppierungsdurchlauf umgestellt (Abschnitt „Stopp D“ unten). Neue, gezielte Regressionstests: ein Zeitraum über eine Jahresgrenze hinweg unterscheidet denselben Monatswert (z. B. Januar) zweier verschiedener Jahre korrekt (Regressionsschutz gegen einen Gruppierungsschlüssel, der nur nach Monat statt nach Jahr **und** Monat gruppiert); eine Ausgabe am 29. Februar eines Schaltjahres wird dem Februar zugeordnet, `monatsverlauf` liefert weiterhin zwölf Monate; `tagesansicht` liefert für Februar eines Schaltjahres alle 29 Tage inklusive eines korrekt zugeordneten 29.; `tagesansicht` summiert weiterhin mehrere Ausgaben desselben Tages korrekt. Alle bereits bestehenden Monatsverlauf-/Tagesansicht-Tests (u. a. die Teilmonat-Randfälle, T-7 aus P9) laufen unverändert grün, keine bestehende Assertion wurde abgeschwächt. |
| `AuswertungenLadezustandTests` (`AusgabenTests`, **T-28**) | `AuswertungenLadezustand` (`@Observable @MainActor`, extrahiert aus `AuswertungenInhaltAnsicht`) nimmt vier einzelne Repository-Protokolle statt des vollen `AppRepositories`-Werts entgegen. Vier eigene, lokal in `AusgabenTests` definierte zählende Fakes (`ZaehlenderAusgabenFake`, `ZaehlenderKategorienFake`, `ZaehlenderHaendlerFake`, `ZaehlenderUnterkategorienFake`) belegen: ein Ladezyklus ohne aktiven Kategorie-Drill-down ruft `suchen` dreimal sowie `KategorieRepository.alle`/`HaendlerRepository.alle` je einmal auf; das anschließende Lesen von `kategorieVerteilung`/`haendlerVerteilung` (simuliert die Umschaltung) ändert keinen Zähler; ein zweiter, echter Ladezyklus verdoppelt alle vier Zähler exakt. Ein separater Zusatzfall belegt, dass `UnterkategorieRepository.fuerKategorie` bei aktivem Drill-down genau einmal aufgerufen wird. Unverändert aus der ursprünglichen Implementierung, vor dem Performance-Bündel entstanden. |
| `HaendlerRepositoryPersistenzTests` (Persistenz, erweitert, Stopp-D-Nachbesserung) | `HaendlerRepository.alle(einschliesslichArchivierter:)` wurde von einem direkten `.sorted { $0.anzeigename ... }`-Komparator (wiederholter `@Model`-Zugriff während der `O(n log n)`-Vergleiche) auf eine Werttyp-Extraktion umgestellt (`sortiereHaendlerMitTieBreak(_:)`, analog `sortiereMitTieBreak(_:nach:)` in `AusgabeRepository+SwiftDataSpeicher.swift`, K14-Entscheidung 16). Neue, gezielte Tests: Tie-Break bei identischem Anzeigenamen ist über feste UUIDs (analog `SchnellhaendlerTests.festeIDNiedriger`/`festeIDHoeher`) nachweislich nach `id.uuidString` aufsteigend, unabhängig von der Einfügereihenfolge; Ergebnisgleichheit bei einem gemischten Bestand (eindeutige Namen, ein echtes Tie-Break-Paar, ein archivierter Händler) gegen eine unabhängig im Test berechnete erwartete Sortierung, sowohl mit als auch ohne archivierte Händler. Der bestehende Test `testAlleSortiertUndFiltert` läuft unverändert grün. |
| `AuswertungenUITests` (UI, neu, **T-41**, präzisiert) | `testAuswertungenHaendlerverteilungUmschaltungOhneHaendlerUndWeitere`: acht per Freitext angelegte Händler unterschiedlicher, kontrollierter Beträge (20,00 € absteigend in 1-€-Schritten) plus eine Ausgabe ohne Händler (bewusst mit dem größten Betrag, 50,00 €, damit sie sicher unter den Top 8 bleibt) belegen sichtbar die Umschaltung „Kategorien \| Händler“, identische Gesamtsumme und identischen Zeitraum vor und nach der reinen Anzeigeumschaltung. Jede Zeile ist ein `Cell`, das über `cells.containing(.staticText, identifier: "auswertungen.haendler.zeile")` gefunden wird (Identifier sitzt laut Accessibility-Hierarchie-Dump nur am `LabeledContent`-Value-Teil, verschmilzt nicht mit dem Namen zu einem gemeinsamen Label) – jede Prüfung ist dadurch an ihre eigene Zeile gebunden, kein appweiter Texttreffer. Da `List` Zeilen lazy materialisiert und nicht alle neun Zeilen gleichzeitig auf den Bildschirm passen, sammelt der Test die tatsächlich sichtbaren Zeilen scrollend ein (fest begrenzt, kein endloses Retry) und weist darüber je einzeln den Betrag von „Ohne Händler“ (50,00 €) und „Weitere“ (13,00 €, der neunte/kleinste Posten) nach sowie, dass die Summe aller eingesammelten sichtbaren Zeilen exakt der angezeigten Gesamtsumme entspricht. Der Nachweis „keine neue Repository-Abfrage“ ist bereits durch T-28 erbracht, nicht Gegenstand dieses UI-Tests (Vermeidung einer UI-Vermutung anstelle des tatsächlichen Belegs). |
| `UebersichtUITests` (UI, neu, **T-42**, präzisiert) | `testUebersichtJuengsteAusgabenZeigenHaendlernamePrimaerUndKategorieAlsFallback`: eine Ausgabe mit per Freitext angelegtem Händler („Edeka Nord“, 12,00 €) und eine Ausgabe ohne Händler über eine Schnellkategorie („Lebensmittel“, 8,00 €). `JuengsteAusgabeZeile` ist als `LabeledContent { Betrag } label: { Titel/Untertitel }` gebaut, dessen Label- und Value-Teil anders als ein einfacher `HStack` (vgl. `AusgabenZeile`) nicht automatisch zu einem einzelnen kombinierten `label`-String verschmelzen (Accessibility-Hierarchie-Dump). Der Nachweis ist deshalb an die jeweilige Zeile (`Cell`) gekoppelt statt an unabhängige, appweite Texttreffer: `cells.containing(.staticText, identifier: "uebersicht.juengste.zeile")` liefert die Zeilen der „Jüngste Ausgaben“-Sektion; innerhalb derselben Zelle, die den Titel „Edeka Nord“ trägt, wird zusätzlich der Betrag 12,00 € geprüft, und innerhalb der davon verschiedenen Zelle mit dem Fallback-Titel „Lebensmittel“ zusätzlich der Betrag 8,00 €. Ein appweiter, von der Zeile losgelöster Treffer (auch aus der Kategorieverteilung, die den eigenen Identifier `uebersicht.kategorien.zeile` trägt) kann den Test dadurch nicht erfüllen. Keine Produktionscodeänderung nötig – die bestehenden Identifier reichten für den zeilengebundenen Nachweis aus. |

**Stopp D – Performance-Nachbesserung (K14, siehe `docs/reviews/p9-1-schritt-10-replan.md`).**
T-34 (`AuswertungsPerformanceTests.testAuswertungsaggregat`) verfehlte nach der ersten Integration der
Händlerverteilung den 250-ms-Zielwert (Median 261,275 ms). Eine kontrollierte, zweistufige Diagnose auf
demselben Arbeitsstand (D-1 bis D-5, danach D1-a bis D1-f und D2-a bis D2-d) identifizierte zwei
plausible, aber nicht als alleinige Ursache erwiesene Kostenstellen: die In-Swift-Sortierung in
`HaendlerRepository.alle(...)` und die wiederholten Filterdurchläufe in `monatsverlauf`/`tagesansicht`.
Beide wurden als eng abgegrenztes, fachlich unverändertes Optimierungsbündel umgesetzt (siehe die beiden
Testgruppen oben).

**Korrektur (Abschlussnachbesserung):** Die Formulierung „der anschließende, einzige neue
T-34-Entscheidungslauf“ war unpräzise und wird hiermit richtiggestellt, ohne den bereits dokumentierten
Messwert zu verändern oder frühere Angaben zu löschen. Nach dem Optimierungsbündel lief T-34 tatsächlich
mindestens **dreimal**, nicht einmal:

1. Innerhalb eines vollständigen `swift test --no-parallel`-Laufs ohne Filter (813 Tests, alle grün,
   T-34 darin enthalten) – dessen einzelne T-34-Messzeile wurde dabei nicht mitprotokolliert (durch
   `tail -40` abgeschnitten); ein Messwert dieses Laufs ist daher nicht dokumentierbar und wird hier
   nicht erfunden.
2. Der isoliert mit `swift test --filter testAuswertungsaggregat --no-parallel` ausgeführte und
   vollständig mit `tee` protokollierte Lauf bei **Median 235,974 ms** (Minimum 234,786 ms, Maximum
   236,909 ms) – unter dem Zielwert, mit rund 14 ms Marge. Dies ist **der einzige vollständig
   protokollierte isolierte Entscheidungslauf**, nicht „die einzige T-34-Ausführung“ nach dem Bündel.
3. Innerhalb des späteren, erfolgreichen `scripts/pruefen.sh`-Laufs vor dem Schritt-10-Commit (dieser
   ruft ebenfalls `swift test --no-parallel` ohne Filter auf); auch hier wurde T-34s einzelne Messzeile
   nicht separat archiviert, ein Messwert ist daher ebenfalls nicht dokumentierbar.

Es ist kein fehlgeschlagener Versuch nach dem Optimierungsbündel aufgetreten – alle drei Ausführungen
waren grün. Die in `docs/reviews/p9-1-schritt-10-replan.md` (Abschnitt „Weiteres Vorgehen“) festgelegte
Vorgabe von **genau einem** neuen T-34-Lauf wurde damit tatsächlich **nicht eingehalten**; dies wird hier
ausdrücklich festgehalten, statt die ursprüngliche (unpräzise) Darstellung stillschweigend zu belassen.

Vollständige Rohlogs beider Diagnoserunden und des isolierten Entscheidungslaufs liegen unter
`docs/reviews/p9-1-schritt-10-nachtrag-logs/`. Die während der ersten Diagnoserunde beobachtete, nicht
kausal erklärte Differenz von rund 17,4 ms zwischen einzeln und im Block gemessenen Teilkosten
(`docs/reviews/p9-1-schritt-10-replan.md`, Abschnitt 3.3.1) bleibt als dokumentierte Messgrenze bestehen,
nicht als erklärte Ursache.

**Risikobasierte Regressionsprüfung.** Neben den neuen Tests wurden gezielt `AusgabenListeFilterUITests`
(verwendet den Händler-Filter, mittelbar von der Sortierungsumstellung betroffen) und `HaendlerUITests`
(unmittelbar berührte Händlerverwaltung, zeigt dieselbe `alle(...)`-Sortierung) erneut ausgeführt – beide
vollständig grün, keine Regression. Andere UI-Testklassen wurden nicht pauschal wiederholt, da Schritt 10
weder deren Ansichten noch deren Datenpfade ändert.

## Testgruppen in P9.1 Schritt 11 (Abschlussmessung)

Schritt 11 setzt die in `docs/reviews/p9-1-schritt-11-replan.md` Abschnitt 7.4 festgelegte,
unabhängig Opus-geprüfte K14-Gegenmaßnahme um: eine neue, eng benannte Repository-Methode
`AusgabeRepository.ausgabenOhneReihenfolge(_ filter: AusgabenFilter) async throws -> [Ausgabe]` –
dieselbe vollständige Filtersemantik wie `suchen(...)` (alle acht `AusgabenFilter`-Felder), aber ohne
zugesicherte Reihenfolge und ohne Sortierungs-/Limitparameter. Implementiert über eine mit
`suchen(...)` geteilte private Funktion `gefilterteZeilen(_:)`
(`AusgabeRepository+SwiftDataSpeicher.swift`); `AuswertungenLadezustand.laden(...)` verwendet sie
ausschließlich für `hauptErgebnis`/`vorperiodeErgebnis`. Vorausgegangen war ein fehlgeschlagener
T-34-Lauf innerhalb der vollständigen Prüfkette (251,603 ms) und dessen kontrollierte Diagnose sowie
eine gezielte, rein lesende Opus-Architekturprüfung – siehe „Fremdnachweis: unabhängige
Opus-Architekturprüfung" unten.

| Testgruppe | Prüft |
|---|---|
| `AusgabeRepositoryVertragsTests` (Domäne, gegen `SpeicherFake`, **D-1 bis D-7**) | `ausgabenOhneReihenfolge(...)`: jedes der sieben nicht-`nurPapierkorb`-Filterfelder einzeln als ID-Menge geprüft (D-1); mehrere Filterfelder kombiniert (D-2); `nurPapierkorb` in beiden Richtungen (D-3); Whitespace-Volltext liefert dasselbe Ergebnis wie kein Textfilter (D-4); leerer Bestand und leeres Ergebnis (D-5); Gesamtsumme des neuen Pfads entspricht exakt der Gesamtsumme von `suchen(...)` (D-6); der Fake liefert für den neuen Pfad bewusst eine von `.datumAbsteigend` abweichende, aber deterministische Reihenfolge (aufsteigend nach `id.uuidString`, feste UUIDs statt zufälliger, damit die abweichende Reihenfolge nicht zufällig zusammenfällt) (D-7). Keine dieser Prüfungen behauptet Reihenfolgegleichheit zu `suchen(...)`. |
| `AusgabeRepositoryPersistenzTests` (Persistenz, echter `SwiftDataSpeicher`, **P-1 bis P-5**) | Dieselben sieben Filterfelder und ihre Kombination gegen einen echten Store, als ID-Menge (P-1/P-2); exakte Zeitraumgrenzen mit je einem Tag davor und danach außerhalb der Grenzen (P-2); Papierkorb in beiden Richtungen (P-3); Volltext über Notiz und Händlername (P-4); P-5 dokumentiert, dass die Extraktion von `gefilterteZeilen(_:)` alle bestehenden `suchen(...)`-Sortier-, Tie-Break-, Limit- und Volltextsuchtests dieser Suite unverändert grün lässt (Regressionsnachweis für die Extraktion selbst). |
| `AuswertungenLadezustandTests` (`AusgabenTests`, **L-1 bis L-5**, erweitert T-28) | `ZaehlenderAusgabenFake` zählt jetzt `suchen`- und `ausgabenOhneReihenfolge`-Aufrufe getrennt: ein Ladezyklus ohne Drill-down ruft `ausgabenOhneReihenfolge` zweimal (Haupt-, Vorperiodenausgaben) und `suchen` einmal (größte Ausgaben) auf – vor Schritt 11 liefen alle drei über `suchen`; die Umschaltung „Kategorien \| Händler" ändert weiterhin keinen Zähler; ein zweiter Ladezyklus verdoppelt alle fünf Zähler (Ausgaben, Kategorien, Händler, Unterkategorien) exakt (L-1). `hauptErgebnis`/`vorperiodeErgebnis` stammen nachweislich aus dem neuen Pfad (eigenständiges Fake-Ergebnis), `groessteAusgaben` bleiben aus dem sortierten Pfad und behalten dessen Reihenfolge (L-2). Ein Fehler im neuen Pfad landet im selben `fehlermeldung`-Zustand, bereits geladene Daten bleiben sichtbar (L-3). Ein älterer, aber erst später abgeschlossener Durchlauf überschreibt keinen inzwischen erfolgreich abgeschlossenen neueren Durchlauf – deterministisch über einen manuell gesteuerten `Freigabepunkt`-Testhelfer statt `Task.sleep` nachgewiesen (L-4). `geladenerZeitraum` bleibt nach der Umstellung weiterhin exakt der Zeitraum des aktuellen Hauptfilters (L-5). |
| `AuswertungsPerformanceTests.testAuswertungsaggregat` (Persistenz, **T-34**, angepasst) | Phase 1 (Korrektheit) und der Messblock verwenden jetzt `ausgabenOhneReihenfolge(...)` statt `suchen(...)` – der tatsächlich im Produkt verwendete Pfad. Die Korrektheitsprüfung ist mengenbasiert (Trefferzahl, `Set<UUID>`-Gleichheit, Gesamtsumme über die Händlerverteilung), keine Reihenfolgebehauptung. Keine sonstige Strukturänderung – insbesondere bleibt die `tagesansicht`-Berechnung für Juni erhalten (siehe „Bekannte Messgrenzen" unten). |

### Isolierte Abschlussmessung T-34/T-35

Nach dem in Kurzplan Abschnitt 1.1 festgelegten Verfahren: zuerst die vollständige Prüfkette einmal
(Regressions-/Freigabegate, T-34/T-35 darin enthalten, aber nicht separat zitiert), danach je ein
isolierter, vollständig mit `tee` protokollierter Lauf.

| Test | Median | Minimum | Maximum | Ziel | Ergebnis |
|---|---|---|---|---|---|
| **T-34** – Auswertungsaggregat (Kalenderjahr, inkl. Händlerverteilung), über `ausgabenOhneReihenfolge(...)` | **210,277 ms** | 209,169 ms | 211,899 ms | < 250 ms | bestanden |
| T-35 – `HaendlerRepository.alle` (300, mit Logo-Deskriptoren) | 12,796 ms | 12,744 ms | 12,889 ms | < 20 ms | bestanden |

Rohlogs: `docs/reviews/p9-1-schritt-11-nachtrag-logs/pruefen-vollstaendig-schritt11-abschluss.log`
(vollständige Prüfkette, 833 Tests in 98 Suiten, alle grün),
`t34-abschlussmessung-schritt11.log`, `t35-abschlussmessung-schritt11.log` (isolierte Läufe). Beide
Tests liefen dadurch **technisch mindestens zweimal** in dieser Sitzung (einmal innerhalb der
Prüfkette, einmal isoliert protokolliert) – nur der isolierte Lauf wird hier zitiert, wie in Kurzplan
Abschnitt 1.1 festgelegt. Zum Vergleich: derselbe isolierte T-34-Lauf gegen den zuvor noch
unveränderten `suchen(...)`-Pfad (vor der Implementierung von `ausgabenOhneReihenfolge(...)` in dieser
Sitzung) maß 233,516 ms – die beobachtete Differenz ist konsistent mit, aber kein separat isolierter
Beweis für den in der Diagnose (Replan Abschnitt 3.2/6) gemessenen Kostenanteil der
Sortiermaschinerie.

### Fremdnachweis: unabhängige Opus-Architekturprüfung

Vor der Implementierung wurde ein frischer, rein lesender Opus-Reviewer ausschließlich zur
Architekturfrage der K14-Gegenmaßnahme konsultiert (kein Schreibzugriff, keine Testausführung, kein
weiterer Agent) – vollständig dokumentiert in `docs/reviews/p9-1-schritt-11-replan.md` Abschnitt 7.3.
Urteil: `APPROVED` für die gewählte Architektur (eigene, eng benannte, sortierungsfreie Methode ohne
`sortierung`-/`limit`-Parameter, über eine mit `suchen(...)` geteilte Filterfunktion), mit fünf
benannten Bedingungen, die diese Implementierung erfüllt (gemeinsame Filterfunktion; kein `limit`-/
`sortierung`-Parameter; T-28/L-1 zählt beide Methoden; T-34 misst und prüft den neuen Pfad ohne
sonstige Strukturänderung; alle übrigen Aufrufer bleiben auf `suchen(...)`). Dies ist ein
**Fremdnachweis** – eine dokumentierte Beratungsleistung, kein durch den Hauptagenten selbst
ausgeführter Test.

### Bekannte Messgrenzen (dokumentiert, keine Kausalitätsbehauptung)

- **N-2 (Opus-Review-Befund, Replan Abschnitt 7.3):** T-34 berechnet weiterhin eine `tagesansicht` für
  Juni, obwohl das Produkt diese bei einem Jahres-Auswertungszeitraum gar nicht aufruft (T-34 misst
  in diesem Punkt etwas mehr als der reale Bildschirmaufbau). Umgekehrt setzt
  `AuswertungenLadezustand.laden(...)` drei serialisierte Lesezugriffe ab (`SwiftDataSpeicher` ist ein
  `actor`, keine echte Parallelität), T-34 misst nur einen davon (misst insofern weniger). Beide
  Abweichungen sind bekannte, bewusst nicht behobene Grenzen – ein Entfernen der `tagesansicht`-Messung
  wäre Testabschwächung, keine Gegenmaßnahme.
- **N-5 (Replan Abschnitt 7.3):** Fetch und Domain-Mapping bleiben nach dieser Gegenmaßnahme mit rund
  182 von rund 213 ms (Diagnosewerte) der weit überwiegende Kostenanteil des Jahresabrufs – der
  K14-Zielwert bleibt dauerhaft knapp. Eine weitere Zerlegung dieser beiden Blöcke ist die
  naheliegende nächste Diagnose, ausdrücklich nicht Teil dieses Pakets.
- **Kontextunterschied zwischen isoliertem Lauf und vollständiger Prüfkette:** wie bereits in Schritt
  10 beobachtet, liegt ein isoliert gemessener T-34-Wert typischerweise unter dem innerhalb der
  vollständigen Prüfkette gemessenen Wert (Systemhintergrundlast durch die übrigen 832 Tests). Diese
  Differenz ist dokumentiert, nicht ursächlich erklärt.
- **Zwei dauerhaft zu pflegende Lesepfade:** `suchen(...)` und `ausgabenOhneReihenfolge(...)` teilen
  sich `gefilterteZeilen(_:)`, begrenzen damit das Drift-Risiko einer künftigen Änderung, beseitigen es
  aber nicht vollständig (Opus-Review, „Verbleibendes Risiko" Punkt 3).

### Phase 2 (Geräteprüfungen) – vom Benutzer beendet, mit dokumentierten Abweichungen abgeschlossen

Im Anschluss an die automatisierte Abschlussmessung wurde die interaktive Gerätephase gemäß
`docs/reviews/p9-1-schritt-11-kurzplan.md`, Abschnitt 2, durchgeführt und auf ausdrückliche Entscheidung
des Benutzers an diesem Punkt beendet. **Dies ist keine Aussage über eine vollständig erfüllte
Akzeptanz** – zwei Punkte (G-5, G-8) bleiben mit dokumentierten, vom Benutzer akzeptierten Abweichungen
offen und für den späteren Stopp-E-Review sichtbar. Detailliertes, schrittweises Protokoll (technische
Ausführung, Gerätebeobachtung und Bewertung getrennt) in
`docs/reviews/p9-1-schritt-11-phase2-protokoll.md`; Auflösung des in Abschnitt 6 des Kurzplans offen
gelassenen Entscheidungspunkts (Stopp B, Fall B) in Abschnitt 8 desselben Kurzplans.

- **Stopp B:** Fall B – nicht mehr als echter Update-/Migrationsnachweis nachholbar, da vor Beginn
  dieser Sitzung kein alter, migrationsfähiger Installationsbestand mehr existierte (App war bereits
  gelöscht). Kein bestandener Migrationstest wird behauptet; Ersatzabdeckung durch die bestehenden
  automatisierten Migrationstests T-18, T-18a, T-44, T-45, T-46 sowie den nachfolgenden G-9-Nachweis.
- **G-0, G-1, G-2, G-3, G-4, G-9:** bestanden.
- **G-6:** bestanden, auf Basis der mitgeteilten Beobachtung (3–5 vollständige Kaltstarts, jeweils unter
  1 Sekunde, kein Einrichtungsbildschirm) als für den Grenzwert Median < 1,5 s ausreichend akzeptiert;
  keine genaueren Einzelwerte erhoben oder behauptet, keine weiteren Messungen durchgeführt.
- **G-5 – teilweise nicht bestanden:** Notizfeld, Abbrechen und Speichern bestanden; das Händlerfeld
  bleibt bei tieferer Position nicht automatisch über der Tastatur sichtbar – bestätigte Reproduktion
  des bereits dokumentierten Gerätebefunds D-7, kein neuer Befund, als Folgearbeit akzeptiert.
- **G-8 – nicht vollständig bestanden, vom Benutzer verbindlich beendet:** VoiceOver in den getesteten
  Bereichen (Schnellzugriffe, Händlerverwaltung) bestanden; größte Schriftgröße nur in der Erfassung
  geprüft, dort Überlappungen festgestellt (nicht-prioritäre Folgearbeit); Händlerverwaltung und
  Zuschnittsansicht für Dynamic Type ungetestet. Keine weiteren G-8-Prüfungen vorgesehen, sofern der
  Benutzer dies nicht später neu priorisiert.
- **Stopp C/G-7 und G-10:** bestanden für die in der Sicherung tatsächlich enthaltenen Inhalte
  (Kategorien, Ausgaben, Zahlungsquelle samt Standardmarkierung, Händlerlogo – alle ohne Duplikate oder
  Fehler wiederhergestellt). Die Sicherung wurde vor dem Setzen der Händler-Standardkategorie erzeugt;
  diese war daher nicht enthalten und wurde nach dem Restore **manuell**, nicht durch den
  Restore-Vorgang selbst, erneut gesetzt. **Verbleibende Nachweisgrenze:** ob eine bei der Sicherung
  tatsächlich gesetzte Standardkategorie den Restore-Weg korrekt übersteht, ist dadurch nicht geprüft.
- **Neue, außerhalb dieser Sitzung liegende Folgearbeit:** Autocomplete-Vorschlagsliste im Händlerfeld
  hinter der Tastatur verdeckt (verwandt mit D-7); Feature-Wunsch nach einem gemeinsamen, nach
  Nutzungshäufigkeit sortierten Top-9-Ranking für Kategorie-/Händler-Schnellzugriffe (3×3-Kachel);
  Feature-Wunsch, die jüngsten Ausgaben in der Übersicht antippbar/bearbeitbar zu machen. Details siehe
  Geräteprotokoll.

Die Akzeptanzmatrix selbst bleibt unverändert (Version 1.2, FREIGEGEBEN). **G-9 als unmittelbare
Voraussetzung für Stopp E ist bestanden.** Stopp E (abschließender unabhängiger Opus-Gesamtreview) ist
**nicht** Teil dieser Sitzung und erfordert einen separaten Auftrag; die oben genannten Abweichungen
(G-5, G-8, Nachweisgrenze Standardkategorie/Restore) bleiben dafür sichtbar dokumentiert.

## P9.1 Stopp E – Nachbesserung nach Codex-Gesamtprüfung

Der unabhängige Stopp-E-Gesamtreview (Basis-Commit `d63d030`) wurde auf ausdrücklichen Benutzerwunsch
durch **Codex** statt durch den ursprünglich vorgesehenen Opus-Reviewer durchgeführt und ergab
`REVISION_REQUIRED` mit den gebündelten Befunden B-1 bis B-5 sowie der zurückgestellten Abweichung G-8.
Nach der Nachbesserung und einer gezielten Codex-Nachprüfung wurde zusätzlich der Befund B-6 (Platzgrenze
der Schnellerfassung bei geöffneter Tastatur und sichtbarer Händlerzeile) freigegeben und behoben.
Vollständige Herleitung, Ursachenanalyse und Review-Provenienz in
`docs/reviews/p9-1-stopp-e-codex-nachbesserung.md`; alle Rohlogs unter
`docs/reviews/p9-1-stopp-e-nachtrag-logs/`. Diese Sektion dokumentiert nur die dadurch geänderte
Testabdeckung bzw. die geänderten Bedienwege, nicht den vollständigen Befund-/Prüfverlauf.

| Testgruppe | Prüft |
|---|---|
| `ErfassungDetailUITests` (erweitert, **B-1**, **B-4**) | `testNeuerHaendlerAusDetailformularUebernimmtGewaehlteKategorieAlsStandard`: Ein im Detailformular per Freitext neu angelegter Händler übernimmt die im Formular gewählte Kategorie als Standardkategorie (E-2) – geprüft über den echten Konstruktionspfad an zwei unabhängigen Stellen (Verwaltungsanzeige und anschließendes Erscheinen als Schnellzugriff). `testFormularBleibtBeiWechselnderVorschlagszahlBedienbar`: Ein fester Höhenrahmen der Händler-Vorschlagsliste (`haendlerVorschlaegeHoehe`) hält das Formular bedienbar, während die Trefferzahl während desselben Tippvorgangs mehrfach zwischen null und drei wechselt – kein Simulatornachweis der tatsächlichen Sichtbarkeit über der echten Gerätetastatur möglich (R-5), daher rein strukturell geprüft (Fokuswechsel, Eingabe, Speichern bleiben funktionsfähig). |
| `ErfassungUITests` (erweitert, **B-5**, **B-6**) | `testTastaturLaesstSichBeiLeeremBetragOhneEingabeUndOhneSpeichernSchliessen`: Bei leerem, fokussiertem Betragsfeld schließt eine „Fertig“-Schaltfläche in der Navigationsleiste (`erfassung.betrag.tastatur_fertig`) die Tastatur, ohne eine Eingabe zu hinterlassen, eine Ausgabe anzulegen oder „Weitere Details“ freizuschalten – läuft mit `mitAutofokus: true`, deckt also ausdrücklich den programmgesteuerten Fokusfall ab, an dem eine zuerst erprobte Tastatur-Werkzeugleiste nachweislich scheiterte (Ursachenanalyse im Review-Dokument). `testWeitereDetailsBleibtBeiGeoeffneterTastaturUndSichtbarerHaendlerzeileErreichbar` (**B-6**, neu): Bei sichtbarer Händler-Schnellzugriffszeile und weiterhin geöffneter Tastatur ist „Weitere Details“ vor dem Scrollen nachweislich nicht antippbar (`isHittable == false`) und wird erst durch Scrollen innerhalb der neuen `ScrollView` (`erfassung.inhalt.scroll`) erreichbar – ausdrücklich ohne den B-5-Ausstieg zuvor zu verwenden; die Tastatur bleibt dabei nachweislich geöffnet (`erfassung.betrag.tastatur_fertig` weiterhin vorhanden). |
| `AuswertungenUITests` (Testhelfer angepasst, interner Opus-Diffreview-Befund **B-7**) | `erfasseMitHaendler(...)` (T-41, achtmal in Folge aufgerufen) schließt jetzt vor dem Tipp auf „Weitere Details“ zuerst über den B-5-Ausstieg die Tastatur: Ab dem zweiten Durchlauf trägt der zuvor angelegte Händler durch B-1 bereits eine Standardkategorie und erfüllt die Schnellzugriffs-Voraussetzung (I-2) – die Händlerzeile erscheint, und ein direkter Tipp bei geöffneter Tastatur träfe dieselbe B-6-Platzgrenze. Reiner Testablaufwechsel, keine geänderte fachliche Zusicherung. |

**Bedienweg-Änderung durch B-6.** `ErfassungAnsicht` verwendet seit dieser Nachbesserung eine
`ScrollView` statt einer nicht scrollenden `VStack` mit abschließendem `Spacer()`. Bei geöffneter
Tastatur und sichtbarer Händlerzeile muss „Weitere Details“ jetzt ggf. durch Scrollen erreicht werden;
`.scrollDismissesKeyboard(.never)` stellt sicher, dass dieses Scrollen die Tastatur nicht selbst
schließt. Der B-5-Ausstieg bleibt als bewusster, expliziter Tastaturausstieg unverändert bestehen.

**Ausstehende Gerätenachprüfung.** Für B-4, B-5 und B-6 steht die physische Gerätebestätigung weiterhin
aus (R-5: kein Simulator kann die reale Tastaturhöhe und -bedienung abbilden). Details und der geplante
Prüfablauf in `docs/reviews/p9-1-stopp-e-codex-nachbesserung.md`.

## Prüfkette stellt sicher

Die lokale Prüfkette `scripts/pruefen.sh` erzwingt:

1. **Formatierung:** Code nach Vorgabe formatiert (Einrückung 4, Zeilenlänge 120).
2. **Kompilation:** Fehlerfreier Build im Swift-6-Modus.
3. **Tests:** Alle Tests bestehen.
4. **Architektur:** Keine `Date()` oder `Calendar.current` in `Sources/` (nur injizierte `Uhr`).
5. **Warnungen:** Werden als Fehler behandelt (Swift-Compiler-Flag `-warnings-as-errors`).

Jede Verletzung stoppt die Prüfkette mit Exit-Code 1 und deutscher Fehlermeldung.
