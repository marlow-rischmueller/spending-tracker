# P9.1 Schritt 10 – Kurzplan: Händlerauswertung und Übersicht mit Händlername

Basis: `docs/reviews/p9-1-akzeptanzmatrix.md` S-8, S-9, E-13, E-14, I-8, I-13, T-09, T-10, T-26 bis
T-28, **T-34**, T-35, T-41, T-42, Stopp D. Ausgangs-Commit `5c65132` (P9.1 Schritt 9, `APPROVED`).
Hauptarbeitsbaum sauber; Zusatz-Worktree `.claude/worktrees/p9-fix-bundle` unverändert auf `d16a85c`,
bleibt unangetastet.

**K14-Marge:** letzter belegter Median 234,61 ms gegen 250 ms – ca. 15,39 ms Puffer. Dieser Schritt ist
laut Matrix bewusst der Ort, an dem die Marge geprüft wird (R-1, Stopp D). Siehe Abschnitt 9.

---

## 1. Vorhandener Code (Grundlage, tatsächlich gelesen)

- `Sources/AusgabenDomain/Auswertung/Auswertung.swift` – enthält bereits
  `gesamtsummeCent`, `verteilungNachKategorie`/`verteilungNachUnterkategorie` (Vorlage für Struktur,
  Tie-Break-Konvention, `nil` sortiert vor jeder UUID), `monatsverlauf`, `tagesansicht`,
  `herkunftAufteilung`. Kein `HaendlerAnteil`, kein `topNMitRest` vorhanden.
- `Sources/AusgabenDomain/Repositories/HaendlerRepository.swift` /
  `Sources/AusgabenPersistenz/HaendlerRepository+SwiftDataSpeicher.swift` – `alle(...)` fetcht nur
  `SDHaendler`-Zeilen (flache Felder inkl. Logo-Deskriptor, **keine** Dateizugriffe) und mapped über
  `domaene(_:)`. Strukturell bereits ohne Bildzugriff – T-35 bestätigt das nur mit Zahlen.
- `Sources/AusgabenDomain/Entitaeten/Haendler.swift`, `HaendlerAnzeige.swift` (Fallbackkette E-7),
  `Ausgabe.haendlerID: UUID?` (bereits seit P5 vorhanden).
- `Ausgaben/Auswertungen/AuswertungenAnsicht.swift` – `AuswertungenInhaltAnsicht` (aktuell `private
  struct`): eigener `AuswertungsFilterkontext`-State, `laden()` lädt parallel per `async let`
  (`ausgaben`, `vorperiodeAusgaben`, `groessteAusgaben`, `kategorienErgebnis`) gegen **einen**
  `SwiftDataSpeicher`-Actor – die `async let`s laufen auf demselben Actor **serialisiert**, nicht
  wirklich parallel; ein weiterer `async let` addiert sich also real zur Laufzeit (wichtig für
  Abschnitt 9). `kategorieVerteilung`/`unterkategorieVerteilung` sind reine `computed properties` über
  das bereits geladene `ausgaben`-Array – kein Fetch beim Drill-down. Genau dieses Muster ist die
  Vorlage für die Händlerverteilung.
- `Ausgaben/Uebersicht/UebersichtAnsicht.swift` – `UebersichtInhaltAnsicht`: lädt `ausgaben`,
  `vorperiodeAusgaben`, `juengsteAusgaben` (limit 5), `kategorienNachID`; Zeile „Jüngste Ausgaben“
  zeigt aktuell nur den Kategorienamen.
- `Ausgaben/Verwaltung/HaendlerDarstellung.swift` – einzige Stelle für die E-7-Fallbackkette
  (Logo → Symbol → `storefront`), inkl. `.accessibilityHidden`-Regel für Listenzeilen ohne
  `kennungPraefix`. Macht pro Instanz einen asynchronen Datei-Check (`HaendlerLogoSpeicher.befund`).
  Geeignet für kleine, feste Zeilenzahlen (Erfassung: 4 Schnellzugriffe; hier: 5 „Jüngste Ausgaben“).
- `Ausgaben/Infrastruktur/Ladekoordinator.swift`, `AusgabenTests/LadekoordinatorTests.swift`,
  `AusgabenTests/VergleichswertTests.swift` – **etabliertes Muster**: UI-adjacente, aber
  SwiftUI-unabhängige Logik einer View wird als eigener `@MainActor`-Typ extrahiert und über
  `@testable import Ausgaben` in `AusgabenTests` (Xcode-Testtarget, Swift Testing, läuft im
  Simulator/auf macOS ohne UI-Rendering) direkt getestet. `AusgabenTests` ist **nicht** mehr leer
  (anders als der P2-Stand in `docs/testing/README.md`) – genau der Ort für T-28.
- `Tests/AusgabenPersistenzTests/AuswertungsPerformanceTests.swift`,
  `Testhilfen/LeistungsMessung.swift` (`gemesseneDauern`, `protokolliereMessung`),
  `Testhilfen/Testkontext.swift` (`neuerSpeicher()`, `testMetadaten(...)`) – bestehende K14-Infrastruktur.
- `Sources/AusgabenTestunterstuetzung/ReferenzbestandGenerator.swift` – `Referenzbestand` enthält
  bereits `haendler: [Haendler]` und `ausgaben`, davon ~80 % mit `haendlerID`, ~20 % `nil` – die
  „Ohne Händler“-Fälle existieren im Referenzbestand bereits, ohne Änderung am Generator.
- `Tests/AusgabenPersistenzTests/HaendlerRepositoryPersistenzTests.swift` – Vorlage für Aufbau/Stil
  neuer Persistenztests.

---

## 2. Domänenänderungen

### 2.1 `Auswertung.HaendlerAnteil` und `verteilungNachHaendler(_:)`

Analog `KategorieAnteil`/`verteilungNachKategorie`:

```swift
public struct HaendlerAnteil: Equatable, Hashable, Sendable {
    public let haendlerID: UUID?   // nil == "Ohne Händler"
    public let summeCent: Int64
}

public static func verteilungNachHaendler(_ ausgaben: [Ausgabe]) -> [HaendlerAnteil] {
    var summen: [UUID?: Int64] = [:]
    for ausgabe in ausgaben {
        summen[ausgabe.haendlerID, default: 0] += ausgabe.betrag.cent
    }
    return summen.map { HaendlerAnteil(haendlerID: $0.key, summeCent: $0.value) }
        .sorted(by: haendlerAnteilVorSortierschluessel)
}
```

Tie-Break exakt wie E-13 vorgeschrieben (identisch zu `unterkategorieAnteilVorSortierschluessel`):
Summe absteigend, dann `haendlerID?.uuidString ?? ""` aufsteigend (`nil` sortiert vor jeder UUID).

- **T-09** (leere Menge → leer): folgt direkt aus der leeren Dictionary-Iteration, keine Sonderbehandlung.
- **T-10** („Ohne Händler“ erscheint, verschwindet nie): `haendlerID == nil` ist ein Dictionary-Key wie
  jeder andere – kein Filter entfernt ihn. „Verschwindet nie“ heißt laut E-13 *bleibt in der Summe
  erhalten*, nicht *bleibt immer Einzelposten* – das ist Sache von `topNMitRest` (2.2).
- **I-8** (Summengleichheit): folgt aus vollständiger Partitionierung ohne Verwerfen – dieselbe
  Beweisstruktur wie bei `verteilungNachKategorie`.

### 2.2 `Auswertung.topNMitRest(_:n:)`

Da die Eingabe (`verteilungNachHaendler`) bereits deterministisch total sortiert ankommt, ist
`topNMitRest` reines Slicing + Zusammenfassen – **kein eigener Tie-Break nötig** (Gleichstände an der
Schnittstelle n/n+1 sind durch die vorgelagerte Sortierung bereits eindeutig aufgelöst, T-26
„Gleichstand an der Grenze“ ist damit ein Test auf `verteilungNachHaendler`s Sortierung, nicht auf
`topNMitRest` selbst).

```swift
public enum TopNMitRestPosten<Anteil: Equatable & Sendable>: Equatable, Sendable {
    case einzelposten(Anteil)
    case weitere(summeCent: Int64, anzahlZusammengefasst: Int)
}

public static func topNMitRest<Anteil>(
    _ anteile: [Anteil], n: Int, summeCent: (Anteil) -> Int64
) -> [TopNMitRestPosten<Anteil>] {
    precondition(n >= 0, "n muss >= 0 sein – der einzige Aufrufer übergibt eine feste Konstante.")
    guard anteile.count > n else { return anteile.map(TopNMitRestPosten.einzelposten) }
    let top = anteile.prefix(n).map(TopNMitRestPosten.einzelposten)
    let rest = anteile.dropFirst(n)
    guard !rest.isEmpty else { return Array(top) }
    return top + [.weitere(summeCent: rest.reduce(0) { $0 + summeCent($1) }, anzahlZusammengefasst: rest.count)]
}
```

Generisch über `summeCent`-Closure statt eines gemeinsamen Protokolls für `KategorieAnteil`/
`HaendlerAnteil` – vermeidet eine Abstraktion, die laut Matrix (Nicht-Scope) ohnehin nur für die
Händleransicht gebraucht wird (CLAUDE.md §6: keine Abstraktion über den tatsächlichen Bedarf hinaus).

- **T-26** Fälle:
  - `n > Anzahl`: `anteile.count > n` ist falsch → alle als `einzelposten`, kein `.weitere`.
  - `n == Anzahl`: ebenfalls `anteile.count > n` falsch (Gleichheit) → alle `einzelposten`, kein
    `.weitere` – „Weitere nur bei tatsächlich zusammengefassten Posten" (Vorgabe des Auftrags) ist
    damit durch den `guard !rest.isEmpty` doppelt abgesichert.
  - `n == 0`: `rest` ist die vollständige Liste; bei nichtleerer Eingabe genau ein `.weitere` mit der
    Gesamtsumme, bei leerer Eingabe `[]` (kein „Weitere“ ohne zusammengefassten Inhalt).
- **T-27** (Summe inkl. „Weitere“ = Gesamtsumme, Zufallsmengen mit festem Seed): folgt aus der
  Partitionierung `prefix(n)`/`dropFirst(n)` ohne Überlappung oder Lücke.
- **Aufrufkonstante:** `Schnellhaendler.standardMaxAnzahl` ist bereits 4 (Schnellzugriffe, Schritt 9)
  und fachlich unabhängig; für die Auswertung wird eine eigene Konstante `n: 8` direkt am Aufrufort in
  `AuswertungenAnsicht`/`AuswertungenLadezustand` verwendet (kein Bedarf für eine weitere globale
  Konstante, da nur eine Aufrufstelle existiert).

Keine Änderung an `KategorieAnteil`/`verteilungNachKategorie` nötig; die Kategorie-Ansicht bleibt ohne
Top-N/„Weitere“ (Nicht-Scope, unverändert aus P9).

---

## 3. Repository-/Ladepfad (Punkt 4, 5 der Aufgabe)

**Kein neuer Repository-Vertrag.** `HaendlerRepository.alle(einschliesslichArchivierter: true)`
existiert bereits, lädt nachweislich keine Logo-Bytes (Signatur kennt keinen `HaendlerLogoSpeicher`).
Verwendung analog `UebersichtAnsicht`/`AuswertungenAnsicht`s bestehendem `kategorienErgebnis`-Aufruf:

```swift
async let haendlerErgebnis = haendlerRepo.alle(einschliesslichArchivierter: true)
```

als weiterer `async let` neben `kategorienErgebnis`, `await`et im selben Block – innerhalb
`AuswertungenLadezustand.laden(...)` (Abschnitt 4.1), nicht mehr direkt in der View. **Kein zweiter
Ladezyklus, keine zweite `.task`/`.onChange`-Auslösung.** Archivierte Händler werden bewusst
mitgeladen (`einschliesslichArchivierter: true`), damit historische Ausgaben archivierter Händler
weiter mit Namen auflösbar bleiben (E-13, E-14).

**Fehlende/nicht auflösbare Händlerreferenz:** eigener deutscher Fallback „Unbekannter Händler“
(neuer Lokalisierungsschlüssel `auswertungen.haendler.unbekannt`) – strukturell nur erreichbar bei
Dateninkonsistenz, da `HaendlerRepository.loeschen(...)` einen referenzierten Händler ablehnt
(`StammdatenLoeschFehler.nochReferenziert`); dennoch spezifiziert und getestet (defensive Tiefe,
analog bestehendem Muster bei Kategorie-Fallbacks).

**Performance-Auswirkung ist real, nicht “kostenlos”** (siehe Abschnitt 9): Da `SwiftDataSpeicher` ein
einzelner Actor ist, serialisieren alle `async let`s auf denselben Actor – die zusätzliche
`haendler.alle(...)`-Zeit addiert sich zur Gesamtlaufzeit von `AuswertungenAnsicht.laden()`. Das ist
exakt R-1/Stopp D, nicht durch „parallele“ `async let`s wegoptimiert.

---

## 4. UI: Umschaltung „Kategorien | Händler“ (S-9, E-13, I-13)

### 4.1 `AuswertungenLadezustand` (Option A, verbindlich entschieden)

**Entschieden, kein weiterer Rückfragebedarf.** Kein Debug-Flag, kein versteckter UI-Testkanal.
Neuer, `internal`, beobachtbarer `@MainActor`-Typ `AuswertungenLadezustand` in
`Ausgaben/Auswertungen/AuswertungenLadezustand.swift`, nach dem etablierten Muster von
`Ladekoordinator`/`Vergleichswert` (`AusgabenTests`, `@testable import Ausgaben`, kein
SwiftUI-Rendering nötig).

**Beobachtbarkeit ist zwingend, nicht optional:** Die View muss auf Änderungen von `ausgaben`,
`vorperiodeAusgaben`, `groessteAusgaben`, `kategorienNachID`, `haendlerNachID`,
`unterkategorienNachID`, `geladenerZeitraum` und `fehlermeldung` neu rendern, sobald `laden(...)`
sie schreibt – ein einfacher, nicht beobachtbarer Referenztyp würde SwiftUI darüber nicht
informieren, die Ansicht bliebe nach einem `laden()`-Aufruf sichtbar veraltet stehen. Der Typ trägt
deshalb `@Observable` (`import Observation`, bereits etablierter Projektstil, siehe
`Ausgaben/Erfassung/RueckgaengigZustand.swift`) zusätzlich zu `@MainActor`:

```swift
import Observation

@Observable
@MainActor
final class AuswertungenLadezustand {
    // ...
}
```

Die View hält genau eine Instanz per `@State` (nicht `@StateObject`/`@ObservedObject` – `@Observable`
statt `ObservableObject`, wie bei `RueckgaengigZustand` bereits im Projekt üblich):

```swift
@State private var ladezustand = AuswertungenLadezustand()
```

`Ladekoordinator` und `drillDownLadekoordinator` bleiben reine interne Implementierungsdetails
desselben Zustandsobjekts (`private let`, siehe Tabelle unten) – sie tragen selbst keine
UI-relevanten, zu beobachtenden Werte und ändern an der Beobachtbarkeitsfrage nichts.

**Vollständiger Umfang – bildet den bisherigen Ladepfad von `AuswertungenInhaltAnsicht` ohne Verlust
einer bestehenden Zusicherung ab:**

| Bisheriger `@State` der View | Wird zu (in `AuswertungenLadezustand`) |
|---|---|
| `ausgaben: [Ausgabe]` | `private(set) var ausgaben: [Ausgabe] = []` |
| `vorperiodeAusgaben: [Ausgabe]` | `private(set) var vorperiodeAusgaben: [Ausgabe] = []` |
| `groessteAusgaben: [Ausgabe]` | `private(set) var groessteAusgaben: [Ausgabe] = []` |
| `kategorienNachID: [UUID: Kategorie]` | `private(set) var kategorienNachID: [UUID: Kategorie] = [:]` |
| *(neu, S-9)* | `private(set) var haendlerNachID: [UUID: Haendler] = [:]` |
| `unterkategorienNachID: [UUID: Unterkategorie]` | `private(set) var unterkategorienNachID: [UUID: Unterkategorie] = [:]` |
| `geladenerZeitraum: Kalenderzeitraum?` | `private(set) var geladenerZeitraum: Kalenderzeitraum?` |
| `fehlermeldung: String?` | `private(set) var fehlermeldung: String?` |
| `ladekoordinator: Ladekoordinator` | `private let ladekoordinator = Ladekoordinator()` |
| `drillDownLadekoordinator: Ladekoordinator` | `private let drillDownLadekoordinator = Ladekoordinator()` |

**Methoden** (Verhalten 1:1 aus dem bisherigen View-Code übernommen, nur der Ort ändert sich):

```swift
import Observation

@Observable
@MainActor
final class AuswertungenLadezustand {
    // ... obige gespeicherte Eigenschaften ...

    /// Inhaltlich exakt der bisherige Rumpf von `AuswertungenInhaltAnsicht.laden()`:
    /// - `filterkontext.aktuellerFilter(heute:)`/`vorperiodeFilter(heute:)` bilden; ein
    ///   `AuswertungszeitraumFehler` setzt `fehlermeldung`, **ohne** die bereits angezeigten Arrays
    ///   zu leeren (Fehlerfall-Vorgabe unverändert – zuvor geladene Daten bleiben sichtbar).
    /// - `async let` auf `ausgabenRepo.suchen(...)` (Haupt-, Vorperioden- und „größte
    ///   Ausgaben"-Fetch – weiterhin drei separate Aufrufe, unverändert), `kategorienRepo.alle(...)`,
    ///   **neu** `haendlerRepo.alle(einschliesslichArchivierter: true)`.
    /// - `unterkategorienRepo.fuerKategorie(...)` weiterhin **nur**, wenn
    ///   `filterkontext.kategorieID != nil` (unverändertes Verhalten, kein zusätzlicher Aufruf ohne
    ///   aktiven Drill-down).
    /// - `istAktuell()`-Prüfung vor jedem Schreiben in die eigenen Eigenschaften – sowohl im
    ///   Erfolgs- als auch im Fehlerpfad (Ladekoordinator-Muster, unverändert übernommen).
    func laden(
        ausgaben ausgabenRepo: any AusgabeRepository,
        kategorien kategorienRepo: any KategorieRepository,
        haendler haendlerRepo: any HaendlerRepository,
        unterkategorien unterkategorienRepo: any UnterkategorieRepository,
        filterkontext: AuswertungsFilterkontext,
        heute: Kalendertag,
        anzahlGroessteAusgaben: Int
    ) async { /* siehe oben */ }

    /// Ersetzt den ladenden Teil von `drillDown(in:)`. Liefert `nil`, wenn ein währenddessen
    /// gestarteter neuerer Aufruf dieser Methode gewonnen hat (Generationsschutz über
    /// `drillDownLadekoordinator`, identisch zum bisherigen Einsatz) – die aufrufende View
    /// unternimmt dann nichts, exakt wie bisher.
    func gueltigeUnterkategorienIDs(
        fuerKategorie kategorieID: UUID, unterkategorien unterkategorienRepo: any UnterkategorieRepository
    ) async -> Set<UUID>? { /* siehe oben */ }

    /// Ersetzt den ersten Teil von `kategorieZuruecksetzen()`: invalidiert einen eventuell noch
    /// laufenden `gueltigeUnterkategorienIDs`-Aufruf.
    func drillDownInvalidieren() {
        _ = drillDownLadekoordinator.neuerDurchlauf()
    }
}
```

`filterkontext` **bleibt `@State` in der View** (steuert Picker/Sheets/`.onChange`, ist
UI-Navigationszustand, keine Ladedaten). Die View ruft `ladezustand.laden(...)` mit dem jeweils
aktuellen `filterkontext`-Wert auf und liest `ladezustand.ausgaben` usw. für ihre `computed
properties` (`kategorieVerteilung`, neu `haendlerVerteilung`, `unterkategorieVerteilung`, ...).
`drillDown(in:)`/`kategorieZuruecksetzen()` bleiben als Methoden der View bestehen, rufen aber die
beiden obigen `AuswertungenLadezustand`-Methoden statt eigenen Codes auf; die eigentliche
`filterkontext.mitKategorie(...)`-Mutation bleibt unverändert Sache der View.

**`anzeigemodus` (Kategorien/Händler-Toggle, Abschnitt 4.2) ist ausschließlich lokaler `@State` in der
View und berührt `AuswertungenLadezustand` nie** – kein Feld, keine Methode, kein Aufruf liest oder
setzt ihn. Das ist die strukturelle Grundlage von T-28: Es gibt keinen Codepfad von einer
`anzeigemodus`-Änderung zu `AuswertungenLadezustand.laden(...)` oder einer der beiden Ladefunktionen.

**Keine Verhaltensänderung gegenüber dem bisherigen View-Code:** Drill-down-Schutz (zwei getrennte
`Ladekoordinator`-Instanzen, exakt wie bisher), Fehlerverhalten (vorherige Daten bleiben bei einem
Ladefehler sichtbar, nur `fehlermeldung` wird gesetzt) und die Bedingung „Unterkategorien nur bei
aktivem Drill-down laden" werden 1:1 übernommen, nicht neu entworfen.

**Warum `laden(...)` vier einzelne Repository-Parameter statt des vollen `AppRepositories`-Typs
nimmt** (kleine, reversible Implementierungsentscheidung, CLAUDE.md §13, hier entschieden statt zur
Rückfrage gestellt): `AppRepositories` bündelt **alle** Repository-Protokolle der App (aktuell 15
Felder, u. a. Wiederholungs-, Sicherungs- und Installationszustand-Repositories), von denen
`laden(...)` nur vier tatsächlich aufruft. Eine Signatur mit dem vollen `AppRepositories`-Typ würde
jeden Test dieser Methode zwingen, für **alle** 15 Felder einen Test-Doppelgänger bereitzustellen,
obwohl nur vier je aufgerufen werden – genau der Fehler, den Abschnitt 8 unten vermeidet. Die View
reicht beim Aufruf weiterhin einfach `repositories.ausgaben`, `repositories.kategorien`,
`repositories.haendler`, `repositories.unterkategorien` durch; am `AppRepositories`-Typ selbst ändert
sich nichts.

### 4.2 UI-Struktur (unabhängig von 4.1)

- Neuer `@State private var anzeigemodus: Verteilungsmodus = .kategorien` (`enum Verteilungsmodus:
  kategorien, haendler` – rein lokaler UI-Zustand, **kein** Teil von `AuswertungsFilterkontext`,
  **keine** `.onChange`-Anbindung an `laden()` – das ist die strukturelle Umsetzung von „reiner
  Anzeigezustand“, I-13).
- `.segmented`-`Picker` im Kopf des bisherigen `kategorienAbschnitt` (Section-Titel wird generischer:
  neuer Schlüssel `auswertungen.verteilung.titel`, Picker-Segmente `auswertungen.verteilung.modus.kategorien`/
  `.haendler`, `accessibilityIdentifier("auswertungen.verteilung.modus")`).
- Bestehende Kategorie-/Unterkategorie-Darstellung (Chart + Liste + Drill-down) bleibt **byteidentisch**
  inklusive aller bestehenden `accessibilityIdentifier` (`auswertungen.kategorien.*`,
  `auswertungen.unterkategorien.*`) – Pflicht für T-30-Regression.
- Neuer Zweig bei `anzeigemodus == .haendler`: Chart (`SectorMark`, gleiche Bauweise wie
  Kategorie-Chart) über `topNMitRest(verteilungNachHaendler(ausgaben), n: 8, summeCent: \.summeCent)`,
  darunter eine Liste der bis zu 9 Zeilen. **Kein Drill-down** (E-13: „Kein Händler-Drill-down“) – die
  Zeilen sind `LabeledContent`, keine `Button`, analog der bestehenden Unterkategorie-Liste (die
  ebenfalls keinen Tap-Handler hat), nicht analog der Kategorie-Liste (die einen Drill-down-Button
  hat). Kein Icon/Logo in dieser Liste – konsistent mit der Unterkategorie-Liste, vermeidet zusätzliche
  `HaendlerDarstellung`-Dateizugriffe in einer bis zu 9-zeiligen, bei jedem Zeitraumwechsel neu
  gerenderten Liste, und ist von E-13 nicht gefordert (anders als E-14 für „Jüngste Ausgaben“, siehe 5).
- Namensauflösung: `haendlerNachID[id]?.anzeigename`, `nil`-Key → `auswertungen.haendler.ohne`
  („Ohne Händler“), `.weitere`-Posten → `auswertungen.haendler.weitere` („Weitere“), nicht auflösbare
  ID → `auswertungen.haendler.unbekannt` („Unbekannter Händler“).
- Neuer Chart-Beschriftungsschlüssel `auswertungen.chart.haendler` (D-3-Muster: `String(localized:)`
  einmalig, nicht pro Chart-Neuaufbau).

---

## 5. Übersicht „Jüngste Ausgaben“ (S-8, E-14)

- `UebersichtInhaltAnsicht.laden()`: zusätzlicher `async let haendlerErgebnis =
  repositories.haendler.alle(einschliesslichArchivierter: true)`, neuer State `haendlerNachID: [UUID:
  Haendler]` – **ein** zusätzlicher `async let` im bestehenden Ladeblock, kein zweiter Ladepfad, keine
  zweite `.task`.
- Neue Zeilenansicht `JuengsteAusgabeZeile` (ersetzt die bisherige einfache `LabeledContent` in
  `Section("uebersicht.juengste.titel")`):
  - Titel: `haendlerNachID[haendlerID]?.anzeigename`, falls `ausgabe.haendlerID != nil` **und**
    auflösbar; sonst `kategorienNachID[ausgabe.kategorieID]?.name ?? ""` (Fallback, **kein**
    „Unbekannter Händler“ hier – E-14 verlangt explizit den Rückfall auf den Kategorienamen, nicht
    einen Händler-Unbekannt-Text; unterscheidet sich bewusst von Abschnitt 4).
  - Untertitel: Kategoriename, **nur wenn** der Titel der Händlername ist (sonst keine Unterzeile –
    Kategorie ist dann bereits der Titel, keine Dopplung).
  - Führendes Icon: `HaendlerDarstellung(haendler:logoSpeicher:)` falls Händler auflösbar (max. 5
    Instanzen je Renderzyklus – vertretbar, gleiche Größenordnung wie die 4
    Schnellzugriffs-Kacheln aus Schritt 9), sonst `Image(systemName: kategorie?.symbol ?? "circle")`
    wie bisher.
  - Bestehende Sortierung (`.datumAbsteigend`), Filterung (`AuswertungsFilterkontext(zeitraumArt:
    .aktuellerMonat)`) und Navigation (keine vorhanden, F-17 hat keinen Tap-Handler auf diese Zeilen)
    bleiben unverändert.
  - `accessibilityIdentifier("uebersicht.juengste.zeile")` bleibt exakt erhalten (T-42 und jeder
    bestehende Test, der diese ID verwendet).
- `UebersichtInhaltAnsicht` benötigt zusätzlich `repositories.haendlerLogos` (bereits Teil von
  `AppRepositories`) als `logoSpeicher`-Parameter für `HaendlerDarstellung`.

---

## 6. Wiederverwendung von Diagramm-/Darstellungsbausteinen (Punkt 7)

| Baustein | Wiederverwendung | Begründung |
|---|---|---|
| `SectorMark`/`Chart`-Aufbau der Kategorie-Sicht | **Struktur kopiert**, nicht generisch geteilt (Precedent: `AuswertungenAnsicht` dupliziert bereits bewusst gegenüber `UebersichtAnsicht`, Entscheidung 3 der P9-Matrix: „jede Ansicht hält ihre eigene, unabhängige UI“) | Ein gemeinsamer generischer Chart-Baustein über Kategorie **und** Händler hinweg würde beide Modelle (Drill-down vs. kein Drill-down, Icon vs. kein Icon) künstlich vereinheitlichen und laut Aufgabenstellung ausdrücklich vermieden werden |
| `HaendlerDarstellung` (E-7-Fallbackkette) | Wiederverwendet **nur** in `UebersichtAnsicht` (Abschnitt 5) | Einzige Stelle im Projekt für Logo/Symbol-Fallback; in der Auswertungsliste (Abschnitt 4) bewusst **nicht** verwendet (kein Icon dort) |
| `Auswertung.verteilungNachKategorie`/`verteilungNachHaendler` | Parallel, keine gemeinsame Basis | Unterschiedliche Schlüsseltypen (`UUID` vs. `UUID?`), keine sinnvolle gemeinsame Abstraktion ohne Generics-Overhead für zwei Aufrufer |
| `topNMitRest` | Nur für Händler verwendet | Kategorie-Sicht hat laut Matrix kein Top-N/„Weitere“ (Nicht-Scope) |

---

## 7. Lokalisierung und Accessibility (Punkt 8)

**Neue Schlüssel** (`Ausgaben/Localizable.xcstrings`, über `scripts/xcstrings_werkzeug.py
normalisieren` einzupflegen, E-17-Verfahren):

| Schlüssel | Text |
|---|---|
| `auswertungen.verteilung.titel` | „Verteilung“ (ersetzt `auswertungen.kategorien.titel` als Section-Header; bestehender Schlüssel bleibt zusätzlich als Wert für das Kategorien-Segment bestehen, nicht gelöscht – Regression) |
| `auswertungen.verteilung.modus.kategorien` | „Kategorien“ |
| `auswertungen.verteilung.modus.haendler` | „Händler“ |
| `auswertungen.haendler.leer` | „Keine Ausgaben im Zeitraum“ (analog `auswertungen.kategorien.leer`) |
| `auswertungen.haendler.ohne` | „Ohne Händler“ |
| `auswertungen.haendler.weitere` | „Weitere“ |
| `auswertungen.haendler.unbekannt` | „Unbekannter Händler“ |
| `auswertungen.chart.haendler` | „Händler“ (Chart-Serienbeschriftung, D-3-Muster) |

**Accessibility-Identifier** (neu): `auswertungen.verteilung.modus`, `auswertungen.haendler.diagramm`,
`auswertungen.haendler.zeile`, `auswertungen.haendler.leer`. Bestehende `auswertungen.kategorien.*`,
`auswertungen.unterkategorien.*`, `uebersicht.juengste.zeile` bleiben unverändert (T-30, T-42).

**Accessibility-Verhalten:** Übersichtszeile führt Händlername/Kategorie immer als Text (Matrix §9);
das `HaendlerDarstellung`-Icon bleibt ohne `kennungPraefix` und ist damit `accessibilityHidden`
(bestehendes Verhalten des Bausteins, keine Änderung nötig). Die Händler-Verteilungsliste in
Abschnitt 4 trägt kein Icon, daher entfällt dort die Frage.

---

## 8. T-28 (siehe auch Abschnitt 4.1)

**Vier** Test-Doppelgänger, lokal in `AusgabenTests` definiert (nicht zwei, nicht drei – `laden(...)`
nimmt laut Abschnitt 4.1 genau vier einzelne Repository-Parameter entgegen, und für jeden davon wird
ein eigener zählender Fake gebraucht):

| Fake | Protokoll | Zählt |
|---|---|---|
| `ZaehlenderAusgabenFake` | `AusgabeRepository` | `anzahlSuchenAufrufe` (jeder `suchen(...)`-Aufruf) |
| `ZaehlenderKategorienFake` | `KategorieRepository` | `anzahlAlleAufrufe` |
| `ZaehlenderHaendlerFake` | `HaendlerRepository` | `anzahlAlleAufrufe` |
| `ZaehlenderUnterkategorienFake` | `UnterkategorieRepository` | `anzahlFuerKategorieAufrufe` |

Jeder Fake liefert ein festes, in-memory vorbereitetes Ergebnis und inkrementiert seinen Zähler vor
der Rückgabe. Kein Bezug zu `SpeicherFake` nötig (der lebt in einem SwiftPM-Testtarget, das für das
Xcode-Testtarget `AusgabenTests` nicht importierbar ist) – da `laden(...)` nur die vier engen
Protokolle sieht, nicht `AppRepositories` (Abschnitt 4.1), muss auch kein Fake für die übrigen elf
`AppRepositories`-Felder existieren.

**Hauptnachweis – ein Ladezyklus ohne aktiven Kategorie-Drill-down**
(`AusgabenTests/AuswertungenLadezustandTests.swift`, `filterkontext.kategorieID == nil`):

| Schritt | `AusgabeRepository.suchen` | `KategorieRepository.alle` | `HaendlerRepository.alle` | `UnterkategorieRepository.fuerKategorie` |
|---|---|---|---|---|
| 1. `laden(...)` einmal aufrufen | 3 (Haupt-, Vorperioden-, größte Ausgaben – unverändert gegenüber dem bisherigen Code) | 1 | 1 | 0 |
| 2. `ladezustand.kategorieVerteilung` **und** `ladezustand.haendlerVerteilung` lesen (simuliert die Umschaltung „Kategorien \| Händler“, **kein** erneutes `laden(...)`) | 3 (unverändert) | 1 (unverändert) | 1 (unverändert) | 0 (unverändert) |
| 3. `laden(...)` ein zweites Mal aufrufen (simuliert einen echten Reload, z. B. Zeitraumwechsel) | 6 | 2 | 2 | 0 |

Schritt 2 ist der eigentliche T-28-Nachweis („Umschaltung löst keinen neuen Repository-Aufruf aus“);
Schritt 3 ist notwendig, damit der Test nicht zufällig an „toten“, nie inkrementierten Zählern grün
wird – er belegt, dass dieselben Fakes bei einem tatsächlichen Reload sehr wohl weiterzählen, und
zwar um exakt dieselben Beträge wie in Schritt 1.

**Separater, kleiner Zusatzfall – aktiver Kategorie-Drill-down** (eigene Testfunktion, **nicht**
Teil der obigen Tabelle, um den Kernnachweis der reinen Anzeigeumschaltung nicht zu verwässern):
`laden(...)` einmal mit einem `filterkontext` aufrufen, dessen `kategorieID` bereits gesetzt ist →
`UnterkategorieRepository.fuerKategorie` wird genau **einmal** aufgerufen (die übrigen drei Zähler
steigen wie in Schritt 1 der obigen Tabelle, das ist hier nicht der Prüfgegenstand). Dieser Fall
prüft ausschließlich die bereits heute bestehende, unveränderte Bedingung „Unterkategorien nur bei
aktivem Drill-down laden“ – nicht `gueltigeUnterkategorienIDs(...)` (das transiente Nachschlagen für
`drillDown(in:)` selbst, das nicht Teil dieses Tests ist).

---

## 9. T-34-Erweiterung und Performance-Risikobewertung (Stopp D, R-1)

### 9.1 Testerweiterung

`Tests/AusgabenPersistenzTests/AuswertungsPerformanceTests.swift`,
`testAuswertungsaggregat()` wird erweitert (kein neuer Test, da Stopp D ausdrücklich das **bestehende**
Auswertungsaggregat inklusive Händlerverteilung misst, nicht ein separates Szenario):

Der Test gliedert sich strikt in zwei getrennte Phasen – **keine** `#expect`-, Protokollierungs- oder
sonstigen Testframework-Aufrufe innerhalb des von `gemesseneDauern` getakteten Closures. Die
Messgrenze soll ausschließlich Produktarbeit messen, keine Assertion-Auswertung.

**Phase 1 – Korrektheitsprüfung, vor der Messung, über den echten Repository-Pfad:**

```swift
let haendlerRepo: any HaendlerRepository = speicher   // zusätzlich zu repo (AusgabeRepository)

let jahresausgaben = try await repo.suchen(filter, sortierung: .datumAbsteigend)
let haendlerVorab = try await haendlerRepo.alle(einschliesslichArchivierter: true)
let haendlerVerteilungVorab = Auswertung.verteilungNachHaendler(jahresausgaben)
let topNVorab = Auswertung.topNMitRest(haendlerVerteilungVorab, n: 8, summeCent: \.summeCent)

// Unabhängige Erwartung direkt aus dem Referenzbestand, nicht aus dem geprüften Code selbst
// (dasselbe Prinzip wie `erwarteteTrefferzahl` oben).
let erwarteteHaendlerSummenNachID: [UUID?: Int64] = Dictionary(
    grouping: bestand.ausgaben.filter { jahr.enthaelt($0.datum) }, by: \.haendlerID
).mapValues { $0.reduce(Int64(0)) { $0 + $1.betrag.cent } }

for anteil in haendlerVerteilungVorab {
    #expect(anteil.summeCent == erwarteteHaendlerSummenNachID[anteil.haendlerID])
}
// "Ohne Händler" ausdrücklich geprüft, nicht nur implizit über die Summenschleife oben:
#expect(erwarteteHaendlerSummenNachID[nil] != nil, "Testaufbau: Referenzbestand ohne 'Ohne Händler'-Fälle.")
#expect(haendlerVerteilungVorab.contains { $0.haendlerID == nil })

let summeAllerTopNPosten = topNVorab.reduce(Int64(0)) { summe, posten in
    switch posten {
    case .einzelposten(let anteil): return summe + anteil.summeCent
    case .weitere(let summeCent, _): return summe + summeCent
    }
}
#expect(summeAllerTopNPosten == Auswertung.gesamtsummeCent(jahresausgaben))
#expect(haendlerVorab.count == bestand.haendler.count)
```

**Phase 2 – Zeitmessung, ausschließlich Produktarbeit:**

```swift
let (median, minimum, maximum) = try await gemesseneDauern {
    let ausgaben = try await repo.suchen(filter, sortierung: .datumAbsteigend)
    _ = Auswertung.gesamtsummeCent(ausgaben)
    _ = Auswertung.anzahl(ausgaben)
    _ = Auswertung.verteilungNachKategorie(ausgaben)
    _ = Auswertung.monatsverlauf(ausgaben: ausgaben, zeitraum: jahr)
    _ = Auswertung.tagesansicht(ausgaben: ausgaben.filter { juni.enthaelt($0.datum) }, monat: juni)
    _ = Auswertung.herkunftAufteilung(ausgaben)
    _ = try await haendlerRepo.alle(einschliesslichArchivierter: true)
    let haendlerVerteilung = Auswertung.verteilungNachHaendler(ausgaben)
    _ = Auswertung.topNMitRest(haendlerVerteilung, n: 8, summeCent: \.summeCent)
}
protokolliereMessung("Auswertungsaggregat (Kalenderjahr, inkl. Händlerverteilung)", median: median, minimum: minimum, maximum: maximum)
#expect(median < .milliseconds(250))
```

Damit misst T-34 exakt das, was `AuswertungenLadezustand.laden(...)` künftig tatsächlich tut
(`ausgaben`-Fetch + alle `Auswertung`-Aggregationen inkl. Händler + `haendler.alle(...)`) – ohne dass
eine Assertion-Auswertung Teil der gemessenen Zeit wird. Die Korrektheit ist bereits vor der Messung
über denselben Repository-Pfad und dieselben `Auswertung`-Funktionen belegt (Phase 1); eine erneute
Prüfung *innerhalb* der sechsfach wiederholten Messung (Warm-up + 5) wäre redundant, da Eingabedaten
und Code zwischen den Wiederholungen unverändert bleiben.

### 9.2 T-35 (neuer Test, gleiche Datei, gleiche Suite)

Wie T-34 (Abschnitt 9.1) strikt in zwei Phasen getrennt – **keine** `#expect`- oder sonstigen
Testframework-Aufrufe innerhalb des von `gemesseneDauern` getakteten Closures.

**Phase 1 – Korrektheitsprüfung, vor der Messung, über den echten Repository-Pfad:**

```swift
let speicher = try neuerSpeicher()   // In-Memory, Testkontext.swift – kein 25k-Fixture nötig
let repo: any HaendlerRepository = speicher
let tag = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
var erwarteterLogoNachIndex: [Int: HaendlerLogo] = [:]
for index in 0..<300 {
    let logo = HaendlerLogo(
        format: "jpeg", kantenlaenge: 512, byteGroesse: 45_000,
        pruefsumme: String(format: "%064x", index)   // gültige Hex-Form, keine echte Datei nötig
    )
    erwarteterLogoNachIndex[index] = logo
    _ = try await repo.speichern(
        Haendler(metadaten: try testMetadaten(tag: tag), anzeigename: "Händler \(index)", logo: logo),
        heute: tag
    )
}

let alleVorab = try await repo.alle(einschliesslichArchivierter: true)
#expect(alleVorab.count == 300)
// Mindestens ein gelesener Deskriptor wird vollständig, unverändert geprüft – nicht nur die Anzahl.
let stichprobe = try #require(alleVorab.first { $0.anzeigename == "Händler 0" })
#expect(stichprobe.logo == erwarteterLogoNachIndex[0])
```

**Phase 2 – Zeitmessung, ausschließlich Produktarbeit:**

```swift
let (median, minimum, maximum) = try await gemesseneDauern {
    _ = try await repo.alle(einschliesslichArchivierter: true)
}
protokolliereMessung(
    "HaendlerRepository.alle (300, mit Logo-Deskriptoren)",
    median: median, minimum: minimum, maximum: maximum
)
#expect(median < .milliseconds(20))
```

`minimum`/`maximum` werden unverändert aus `gemesseneDauern`s Rückgabe übernommen, nicht durch den
Median ersetzt (gleiches Muster wie bei den beiden bestehenden Tests oben in dieser Datei).

„Keine Bilddateien geladen“ ist hier **strukturell**, nicht nur gemessen belegt: Es existiert keine
echte Logodatei auf der Platte (nur der Deskriptor in der Datenbank), und `HaendlerRepository.alle(...)`
nimmt laut Protokoll gar keinen `HaendlerLogoSpeicher` entgegen – ein Bildzugriff ist an dieser Stelle
kompilatorisch unmöglich, nicht nur unwahrscheinlich.

### 9.3 Risikobewertung der ~15 ms-Marge

- **Kann die Händlerverteilung im selben Aggregationsdurchlauf entstehen wie die bestehenden
  Auswertungen?** Für die reine Berechnung ja, strukturell: `Auswertung.verteilungNachHaendler(ausgaben)`
  iteriert wie `verteilungNachKategorie` einmal über dasselbe bereits geladene `ausgaben`-Array. Das
  ist aber **eine weitere, eigene lineare Iteration** über die Ausgabenmenge – zusätzlich zu den fünf
  bereits bestehenden Aggregationsdurchläufen, nicht kostenlos in einen davon eingeschmolzen. Die
  Konstante pro Element ist voraussichtlich klein (ein Dictionary-Update je Ausgabe, analog
  `verteilungNachKategorie`), aber „voraussichtlich klein" ist eine Vermutung, keine Messung. Daneben
  steht als **zweiter, unabhängiger** Kostenpunkt der zusätzliche `haendler.alle(...)`-Fetch
  (Abschnitt 3) – der lässt sich nicht in denselben `ausgaben`-Fetch verschmelzen, weil er eine andere
  Tabelle (`SDHaendler` statt `SDAusgabe`) liest. **Beide Kostenpunkte werden gemeinsam durch T-34
  gemessen** (Abschnitt 9.1, Phase 2); dieser Plan trifft keine Vorabbehauptung, welcher der beiden in
  der Praxis dominiert – das zu klären ist bei einem `REPLAN_REQUIRED` Teil der Diagnose unten, nicht
  Teil dieser Planung.
- **Realistische Größenordnung des Fetch-Anteils:** `HaendlerRepository.alle(...)` liest nur
  `SDHaendler`-Zeilen (keine Bild-I/O, T-35 misst das bei 300 Zeilen). Der Referenzbestand hat deutlich
  weniger Händler als 300 (siehe `ReferenzbestandGenerator`); der Fetch-Anteil an der T-34-Zusatzkost
  dürfte klar unter der in T-35 gemessenen 300-Zeilen-Zeit liegen – der Iterations-Anteil ist davon
  unabhängig und wird durch T-35 nicht mitgemessen. Trotzdem: Bei 234,61 ms Ausgangsmedian und nur
  ~15 ms Marge ist jede zweistellige Millisekundenzahl real riskant – **keine Vermutung ersetzt die
  Messung in Stopp D.**
- **Keine vorsorgliche Optimierung außerhalb von Schritt 10** (Auftragsvorgabe). Bewusst **kein**
  Vorziehen der in `persistenz-schema.md` erwähnten, zurückgestellten `monatsverlauf`/
  `tagesansicht`-Optimierung, solange T-34 nicht tatsächlich scheitert.
- **Konkreter Diagnose-/Replan-Pfad bei T-34 ≥ 250 ms** (R-1, Stopp D):
  1. Sofort `REPLAN_REQUIRED` dokumentieren (eigenes Befunddokument analog
     `docs/reviews/p9-k14-variante-b-befund.md`/`-e-befund.md`), Schritt 10 **nicht** committen.
  2. Erste Gegenmaßnahme laut Matrix: Händlerstammdaten **gemeinsam mit den Kategorien** in einem
     einzigen zusätzlichen Aufruf laden – d. h. prüfen, ob `kategorien.alle(...)` und
     `haendler.alle(...)` strukturell zu einem gemeinsamen, actor-internen Fetch zusammengelegt werden
     können (z. B. eine neue, eng zugeschnittene `SwiftDataSpeicher`-interne Methode, die beide
     `FetchDescriptor`s im selben `ModelContext`-Aufruf ausführt, ohne einen neuen Repository-Vertrag
     zu erzwingen). Das ist selbst bereits eine Architekturentscheidung mit Implikationen für
     `AppRepositories` und wird **nicht** vorab umgesetzt, sondern nur bei tatsächlichem T-34-Fehlschlag
     betreten.
  3. Reicht das nicht: die in `persistenz-schema.md` dokumentierte, bislang zurückgestellte
     `monatsverlauf`/`tagesansicht`-Gruppierungsoptimierung vorziehen (bereits als Option benannt,
     nicht neu erfunden).
  4. Keine Wiederholung des Laufs bis er zufällig grün wird, keine Änderung des 250-ms-Zielwerts
     (Auftragsvorgabe, Matrix Abschnitt 10.3).

---

## 10. Implementierungsreihenfolge (kleine interne Etappen, ein gemeinsamer Schritt-10-Commit)

**Option A (Abschnitt 4.1) ist entschieden – keine weitere Rückfrage nötig.** Sonnet implementiert
nach dieser erneuten Gegenprüfung direkt in der folgenden Reihenfolge, ohne an Abschnitt 4.1 erneut
anzuhalten.

1. **Domäne, ohne UI:** `Auswertung.HaendlerAnteil`, `verteilungNachHaendler(_:)`, `topNMitRest(_:n:summeCent:)`.
   → **T-09, T-10, T-26, T-27** (`swift test --no-parallel`, reine Domäne, keine Simulatorlast).
2. `AuswertungenLadezustand` nach Abschnitt 4.1 extrahieren (Verschieben des bereits vorhandenen
   `laden()`-Codes in die neue Klasse + neuem `haendlerNachID` + den vier engen Repository-Parametern;
   kein Verhaltensunterschied für den bestehenden Kategorie-/Drill-down-Pfad).
   → **T-28** (Hauptnachweis + Drill-down-Zusatzfall, Abschnitt 8) in `AusgabenTests` (Swift Testing,
   kein XCUITest, keine Simulatorlast für diesen Test).
3. **T-35 isoliert**, auf ruhigem System, ohne parallele Simulatorlast (`swift test --filter
   AuswertungsPerformanceTests --no-parallel` oder gezielt die eine `@Test`-Funktion) – eigene,
   von T-34 unabhängige Messung, Grenzwert < 20 ms.
4. **Händlerverteilung tatsächlich in `AuswertungenAnsicht`/`UebersichtAnsicht` integrieren** (Abschnitt
   3–6): zusätzlicher `async let haendlerErgebnis` in `AuswertungenLadezustand.laden(...)`, Picker,
   Händler-Chart/-Liste, „Jüngste Ausgaben“-Zeile.
5. **Unmittelbar nach vollständiger Integration wird T-34 genau einmal isoliert gemessen**, auf
   ruhigem System, **nicht** parallel zu einem Simulator- oder UI-Testlauf.
   - **Median < 250 ms:** weiter zu Schritt 6.
   - **Median ≥ 250 ms:** sofort `REPLAN_REQUIRED` (Abschnitt 9.3). Keine Wiederholung des Laufs, bis
     er zufällig grün wird; kein Committen von Schritt 10; keine Änderung des 250-ms-Grenzwerts.
     Diagnosepfad wie in 9.3 beschrieben; erst nach dessen Ergebnis geht es hier weiter, oder der
     Schritt wird als `REPLAN_REQUIRED` dokumentiert und abgebrochen.
6. **Erst bei bestandenem T-34:** gezielte UI-Tests **T-41, T-42** (`AuswertungenUITests`,
   `UebersichtUITests`).
7. Betroffene Auswertungs-, Übersichts- und Filter-Regressionsklassen (`AuswertungenUITests`,
   `UebersichtUITests`, `AusgabenListeFilterUITests` soweit von E-15/Zeitraumzeile betroffen – hier nur
   Bestandsschutz, keine inhaltliche Änderung) laufen lassen → **T-30-Regression**.
8. Dokumentation aktualisieren (`docs/testing/README.md` neuer Abschnitt „P9.1 Schritt 10“,
   `docs/architecture/systemuebersicht.md` Ergänzung `Auswertung.HaendlerAnteil`/`topNMitRest`,
   ggf. `docs/architecture/persistenz-schema.md` falls Abschnitt 9.3 Punkt 2 tatsächlich greift).
9. **Zum Abschluss einmal `scripts/pruefen.sh` auf ruhigem System**, K14 dabei nicht parallel zu
   UI-/Simulatorläufen (deckt `swift test --no-parallel` inkl. `AuswertungsPerformanceTests` erneut ab
   – bewusste Wiederholung, kein zusätzlicher Testinhalt).
10. **Ein gemeinsamer Commit** `P9.1 Schritt 10: Händlerauswertung und Übersicht` – **nur wenn Schritt 5
    T-34 < 250 ms bestätigt hat** (Auftragsvorgabe, Stopp D). Git-Diff-Prüfung vorab: nur die in
    Abschnitt 11 der Akzeptanzmatrix für Schritt 10 vorgesehenen Dateien, `Ausgaben.xcodeproj/project.pbxproj`
    einzeln geprüft (neue Dateien eingetragen, keine fremden `DEVELOPMENT_TEAM`-Reste, Abschnitt 0.1
    der Matrix weiterhin zu beachten, falls dort noch etwas offen ist).

---

## 11. Explizit außerhalb dieses Plans (Bestätigung)

Schritt 11, P10/P11, CloudKit, Design/App-Icon, Schema-/Migrationsänderungen, Import-/Export- und
Logo-Lebenszyklusänderungen, N-1/N-3/N-4/N-5 aus Schritt 8, Gerätebuilds/iPhone-Prüfungen. Stopp
C/G-7, G-1, G-2, Stopp B, G-0, G-3 bis G-5 bleiben offen und unangetastet.

---

## 12. Stand nach dieser Korrektur

- **Abschnitt 4.1 ist entschieden:** `AuswertungenLadezustand` (Option A) wird verbindlich umgesetzt,
  kein Debug-Flag, kein versteckter UI-Testkanal, keine weitere Rückfrage vor der Implementierung.
- **T-28** ist mit exakten Aufrufzahlen für vier benannte, einzelne Test-Doppelgänger festgelegt
  (Abschnitt 8), getrennt in Hauptnachweis (reine Anzeigeumschaltung) und separaten
  Drill-down-Zusatzfall.
- **T-34** misst ausschließlich Produktarbeit; jede Korrektheitsprüfung liegt vor der Zeitmessung,
  nicht im getakteten Closure (Abschnitt 9.1).
- Die Performance-Risikobewertung behauptet nicht mehr, die zusätzliche Iteration sei kostenlos –
  beide Zusatzkostenpunkte (Iteration und Fetch) werden ungewichtet gemeinsam durch T-34 gemessen
  (Abschnitt 9.3).
- Alle übrigen Festlegungen in diesem Dokument folgen weiterhin direkt aus der bereits freigegebenen
  Akzeptanzmatrix oder aus bestehendem, tatsächlich gelesenem Code (E-7/`HaendlerDarstellung`,
  Entscheidung 3/getrennte UI je Ansicht, bestehende Tie-Break-Konvention) – keine weitere neue,
  nicht bereits abgeleitete Architekturentscheidung. Es verbleibt keine offene Architekturfrage für
  diesen Schritt.
