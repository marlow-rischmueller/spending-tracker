# Projektstruktur der Ausgaben-Tracking-App

## Überblick

Das Projekt folgt der in ADR-010 festgelegten Aufbaustruktur: Eine SwiftPM-Bibliothek für die Fachlogik (AusgabenDomain), die auf dem Mac ohne Simulator testbar ist, und ein separates Xcode-App-Projekt für die Benutzeroberfläche (`Ausgaben.xcodeproj`, seit Paket P2).

## Verzeichnisstruktur

```
app_coding_test/
├── Package.swift                  # SwiftPM-Paketdefinition
├── Sources/
│   ├── AusgabenDomain/             # Wertetypen, Entitäten, Fachlogik, Repositories/ (Protokolle),
│   │                               # Einrichtung/ (Standarddaten, ab P4)
│   ├── AusgabenPersistenz/         # SwiftData-Umsetzung der Repository-Protokolle (ab P3)
│   └── AusgabenTestunterstuetzung/ # Test-Fixtures für beide Testtargets, kein Bibliotheksprodukt (ab P9)
├── Tests/
│   ├── AusgabenDomainTests/        # Unit-Tests (Swift Testing)
│   └── AusgabenPersistenzTests/    # Persistenz-/Integrationstests + Migrationstests (ab P3)
├── .swift-format                  # Formatierungskonfiguration
├── scripts/
│   ├── pruefen.sh                 # Lokale Prüfkette (bash)
│   └── xcstrings_werkzeug.py      # Localizable.xcstrings normalisieren/prüfen (ab P9.1, E-17)
├── docs/
│   ├── architecture/
│   │   └── projektstruktur.md     # Diese Datei
│   ├── testing/
│   │   └── README.md              # Testebenen und Strategie
│   └── decisions/                 # ADRs und Entscheidungsdokumentation
├── Ausgaben.xcodeproj              # App-Projekt, manuell angelegt und versioniert (ADR-010 §4.5)
├── Ausgaben/                       # App-Quellen, synchronisierter Ordner
│   ├── AusgabenApp.swift           # Einstiegspunkt (@main), Persistenz-Initialisierung (ab P4)
│   ├── Infrastruktur/AppRepositories.swift  # Environment-Bündel der Stammdaten-Repositories (ab P4)
│   ├── Navigation/WurzelAnsicht.swift  # TabView über die fünf Bereiche aus F-24
│   ├── Verwaltung/                 # Stammdatenverwaltung: Kategorien, Unterkategorien,
│   │                               # Zahlungsquellen, F-06/F-07/F-08 (ab P4); Händler,
│   │                               # F-05 (ab P9.1 Schritt 6), mit eigenem Logo,
│   │                               # Zuschnitt und Fallbackkette (ab P9.1 Schritt 7)
│   ├── Papierkorb/                 # Papierkorb gelöschter Ausgaben, F-10 (ab P6)
│   ├── Sicherung/                  # Sicherungsstände, JSON-Export/-Import, F-21/F-22 (ab P6)
│   ├── Uebersicht/, Auswertungen/  # je ein Platzhalter-View
│   ├── Assets.xcassets/            # AccentColor, App-Icon-Platzhalter
│   └── Localizable.xcstrings       # String-Katalog, Deutsch (ADR-002)
├── AusgabenTests/                  # App-Unit-Testtarget (vom Projektassistenten angelegt, bewusst ohne Testfälle)
└── AusgabenUITests/                # XCUITest, iOS-26-Simulator
```

## Targets und Abhängigkeitsrichtung

### AusgabenDomain (Paket-Target)

- **Inhalt:** Wertetypen, Entitäten, Geschäftslogik, Repository-Schnittstellen
- **Abhängigkeiten:** Keine
- **Imports:** Nur Standardbibliothek, kein SwiftUI, kein SwiftData
- **Plattformböden:** iOS 18, macOS 14 (konservativ, da nur reine Fachlogik)
- **Zweck:** Technische Erzwingung der Architekturgrenze. SwiftUI kann gar nicht importiert werden.

### AusgabenDomainTests (Paket-Test-Target)

- **Inhalt:** Unit-Tests für AusgabenDomain
- **Test-Framework:** Swift Testing (nicht XCTest)
- **Abhängigkeiten:** AusgabenDomain
- **Ausführung:** `swift test` auf dem Mac-Host, kein Simulator erforderlich
- **Geschwindigkeit:** Sekunden bis Dutzende Sekunden pro Test-Suite

### Ausgaben (App-Target, seit P2)

- **Plattform:** iOS 26.0, iPhone-only (ADR-001)
- **Bundle Identifier:** `com.marlow.ausgaben`
- **Abhängigkeiten:** AusgabenDomain (lokale Package-Abhängigkeit, `relativePath = .` im Xcode-Projekt). Seit P4 zusätzlich `AusgabenPersistenz` als Abhängigkeit des App-Targets verdrahtet (`project.pbxproj`, `XCSwiftPackageProductDependency`) – `AusgabenApp` öffnet darüber den produktiven `ModelContainer` und reicht die Repositories über `AppRepositories`/`EnvironmentValues` an die Ansichten durch.
- **Inhalt:** `WurzelAnsicht` (TabView, `Bereich`-Enum) mit den fünf Bereichen aus F-24 – Übersicht, Ausgaben, Erfassung, Auswertungen, Verwaltung. Auf dem iPhone startet die App im Bereich Erfassung. Seit P4 zeigt „Verwaltung" echte Stammdaten (Kategorien, Unterkategorien, Zahlungsquellen). Seit P9.1 Schritt 5 legt `AusgabenApp.initialisieren()` die Standardkategorien und die Zahlungsquelle „Bar" automatisch und atomar an, bevor die Wurzelansicht erscheint – der frühere, überspringbare Einrichtungsbildschirm (`Ausgaben/Einrichtung/`) entfällt vollständig.
- **Lokalisierung:** `Localizable.xcstrings`, Deutsch als `sourceLanguage`/`developmentRegion`. Views referenzieren ausschließlich Schlüssel (z. B. `"navigation.tab.uebersicht"`), keine literalen deutschen Texte (ADR-002).
- **Testebene:** XCUITest gegen iOS-26-Simulator-Runtime (nicht in der schnellen Schleife, siehe `docs/testing/README.md`)

### AusgabenTests (App-Unit-Testtarget)

Vom Xcode-Projektassistenten zusammen mit `AusgabenUITests` angelegt, absichtlich ohne Testfälle: App-eigene Fachlogik existiert nicht, alle Fachlogik-Tests laufen in `AusgabenDomainTests`. Bleibt leer, bis das App-Target selbst Logik enthält, die nicht in `AusgabenDomain` gehört.

### AusgabenUITests (App-UI-Testtarget)

XCUITest gegen die echte Oberfläche, iOS-26-Simulator erforderlich. Seit P2: Erreichbarkeit aller fünf Bereiche, Standardbereich „Erfassung" auf dem iPhone, Wechsel zwischen Bereichen, Startperformance. Läuft nicht in `scripts/pruefen.sh` (ADR-010 §6).

### AusgabenPersistenz (Paket-Target, seit P3)

- **Inhalt:** SwiftData-Umsetzung der Repository-Protokolle aus AusgabenDomain (`SwiftDataSpeicher`),
  versionierte Schemata und Migrationsplan (`Schema/`), Domänen-Mapping (`Mapping/`). Details in
  [`persistenz-schema.md`](persistenz-schema.md).
- **Abhängigkeiten:** AusgabenDomain
- **Imports:** SwiftData; einziges Target, das SwiftData importieren darf (ADR-003)
- **Plattformböden:** iOS 18, macOS 14 (identisch zum Paket – SwiftData benötigt mindestens iOS
  17/macOS 14, die bestehenden Böden erfüllen das bereits ohne Anhebung)

### AusgabenPersistenzTests (Paket-Test-Target, seit P3)

- **Inhalt:** Persistenz-/Integrationstests gegen In-Memory-Container sowie echte Migrationstests
  gegen den eingecheckten Fixture-Store unter `Fixtures/SchemaV1/`
- **Test-Framework:** Swift Testing
- **Abhängigkeiten:** AusgabenPersistenz, AusgabenDomain
- **Ausführung:** `swift test --no-parallel` auf dem Mac-Host, kein Simulator erforderlich –
  `--no-parallel` ist erforderlich, siehe „Bekannte Einschränkungen" unten und
  [`persistenz-schema.md`](persistenz-schema.md)

### AusgabenTestunterstuetzung (Paket-Target, seit P9, Opus-Review-Befund I-11)

- **Inhalt:** `ReferenzbestandGenerator` – der deterministische 25.000-Ausgaben-Referenzbestand für die
  K14-Leistungstests (P9-Akzeptanzmatrix Entscheidung 10/11)
- **Abhängigkeiten:** AusgabenDomain
- **Bewusst kein Bibliotheksprodukt:** Anders als `AusgabenDomain`/`AusgabenPersistenz` erscheint dieses
  Target **nicht** unter `products:` in `Package.swift`. Nur `AusgabenDomainTests` und
  `AusgabenPersistenzTests` hängen davon ab; weder `AusgabenDomain` noch `AusgabenPersistenz` noch das
  App-Target verweisen darauf. Ein reiner Ordner-Move von `ReferenzbestandGenerator.swift` unterhalb von
  `Sources/AusgabenDomain/` hätte daran nichts geändert – SwiftPM zieht Targetgrenzen am
  Top-Level-Verzeichnis unter `Sources/`, nicht an Unterordnern. Erst ein eigenes Target stellt sicher,
  dass der Generator nicht in das ausgelieferte `AusgabenDomain`-Produkt (und damit ins App-Binary)
  gelinkt wird. Keine Änderung an ADR-010 oder den beiden öffentlichen Paketprodukten selbst.

## Plattformböden und ihre Begründung

**AusgabenDomain:** iOS 18, macOS 14

- Die reine Fachlogik benötigt keine neueren APIs.
- Ein konservativer Boden hält die Optionen für zukünftige Nutzungen offen.
- Der Mac-Host für Tests muss keine iOS-26-exklusiven APIs verwenden.

**AusgabenPersistenz (seit P3):** iOS 18, macOS 14 – identisch zum Paket. SwiftData selbst benötigt
mindestens iOS 17/macOS 14; die bestehenden Böden erfüllen das bereits, eine Anhebung war nicht
nötig.

**App-Target (Ausgaben, ab P2):** iOS 26

- ADR-001 legt iOS 26 verbindlich fest.
- Keine Rückwärtskompatibilität zu älteren iOS-Versionen ist wirtschaftlich sinnvoll.

## Prüfkette (`scripts/pruefen.sh`)

Die Prüfkette läuft auf der lokalen macOS-Umgebung und deckt Fachlogik und Persistenz ab, nicht die Oberfläche. Sie wird vor jedem Git-Commit ausgeführt.

### Schritte (in dieser Reihenfolge)

1. **Formatprüfung** (`xcrun swift-format lint --strict --recursive Sources Tests`)
   - Prüft Einrückung (4 Leerzeichen) und Zeilenlänge (120).
   - Muss bestehen, bevor ein Commit erfolgt.

2. **Build** (`swift build -Xswiftc -warnings-as-errors`)
   - Übersetzt AusgabenDomain im Swift-6-Sprachmodus.
   - `swiftSettings: [.swiftLanguageMode(.v6)]` in Package.swift.
   - Die Warnungsfreiheit wird über das Compiler-Flag `-Xswiftc -warnings-as-errors` im Prüfskript erzwungen, nicht in Package.swift.

3. **Tests** (`swift test -Xswiftc -warnings-as-errors --no-parallel`)
   - Führt alle Tests in AusgabenDomainTests und AusgabenPersistenzTests aus.
   - Swift Testing (`import Testing`, nicht XCTest).
   - `--no-parallel` ist seit P3 erforderlich: Gleichzeitig laufende Testfunktionen, die je einen
     eigenen In-Memory-`ModelContainer` anlegen (`AusgabenPersistenzTests`), lösen vereinzelt einen
     SwiftData-Absturz aus. Details in [`persistenz-schema.md`](persistenz-schema.md).

4. **Architekturprüfung**
   - Grep in `Sources/` nach direkten Zugriffen auf `Date()`, `Date.now` oder `Calendar.current`.
   - ADR-006 verlangt eine injizierte Uhr für reproduzierbare Tests (Schaltjahr, Monatsende).
   - Genau eine dokumentierte Ausnahme ist zulässig: `SystemUhr.heute()` (`Uhr.swift`), markiert
     mit dem Kommentar `ARCHITEKTUR-AUSNAHME-SYSTEMUHR` auf derselben Zeile wie der Zugriff. Das
     Skript zählt zusätzlich, wie oft dieser Marker in `Sources/` insgesamt vorkommt, und bricht ab,
     wenn es nicht exakt einmal ist – das verhindert sowohl eine kopierte Ausnahme für einen
     versteckten weiteren Zugriff als auch eine entfernte Markierung bei fortbestehendem Zugriff.
   - Bei Fund: Fehler mit klarer deutscher Meldung und Fundstelle, Exit-Code 1.

5. **Signing-Rückfallschutz** (E-16, ADR-012, T-43)
   - Bricht ab, sobald `Ausgaben.xcodeproj/project.pbxproj` das Wort `DEVELOPMENT_TEAM` enthält.
   - Verhindert das versehentliche Committen der persönlichen Team-ID, die Xcode bei jeder
     Signing-Berührung in die versionierte Datei zurückschreibt; der Wert gehört ausschließlich in
     die ignorierte `Konfiguration/Signing.local.xcconfig`.

6. **Lokalisierungsprüfung** (`python3 scripts/xcstrings_werkzeug.py pruefen`, E-17, T-31, I-14)
   - Bricht ab bei einem sichtbaren, unübersetzten Entwicklungsschlüssel in
     `Ausgaben/Localizable.xcstrings` und bei einem im Code (`Ausgaben/**/*.swift`) verwendeten
     Schlüssel, der im Katalog fehlt.
   - Löst bewusst **keinen** Abbruch aus bei deutschem Quelltext als Schlüssel (der SwiftUI-Fallback
     ist dann bereits der korrekte Text) oder bei `%`-Formatzeichenfolgen.
   - `scripts/xcstrings_werkzeug.py normalisieren` schreibt die Datei zusätzlich verlustfrei in die
     kanonische, eingecheckte Formatierung zurück (siehe unten „Lokalisierungskatalog").

### Ausführung

```bash
bash scripts/pruefen.sh
```

Läuft vom Projektwurzelverzeichnis aus. Alle Ausgaben sind deutsch. Jeder Fehler führt sofort zum Abbruch mit Exit-Code != 0.

### Werkzeuge

- `xcrun swift-format` — mit Xcode geliefert
- `swift` CLI — mit Xcode geliefert
- `grep` — macOS-Standard
- `bash` — macOS-Standard
- `python3` — macOS-Standard (seit P9.1, `scripts/xcstrings_werkzeug.py`)

Keine zusätzlichen Installationen oder Homebrew erforderlich.

## Testabdeckung pro Ebene

| Ebene | Framework | Target | Host | Geschwindigkeit | Umfang |
|-------|-----------|--------|------|-----------------|--------|
| Unit | Swift Testing | AusgabenDomainTests | Mac | ✓✓✓ | Geld, Datum, Fachlogik |
| Persistenz/Migration (seit P3) | Swift Testing | AusgabenPersistenzTests | Mac | ✓✓ | SwiftData-Repositories, Transaktionsatomarität, Schemamigration |
| UI (ab P2) | XCUITest | Ausgaben-UITests | iOS-26-Simulator | ✓ | Workflows, Accessibility |

Die schnelle Schleife (Entwicklung → Test → Commit) deckt die Fachlogik ab. UI-Regressionen werden in der Abnahme (P11) gefunden.

## Swift-6-Modus

Alle Targets nutzen Swift 6 im strikten Modus:

```swift
swiftSettings: [.swiftLanguageMode(.v6)]
```

Dies erzwingt vollständige Concurrency-Sicherheit und sichere Initialisierung. Der Code baut ohne Warnungen.

## .swift-format Konfiguration

- **Einrückung:** 4 Leerzeichen
- **Zeilenlänge:** 120 Zeichen
- **Regeln:** Standard aus Xcode, kein exotischer Stil
- **Force-Unwrap und Force-Try:** Verboten (Datenintegrität geht vor)

Datei: `.swift-format` (JSON). Die Konfiguration wird mit `xcrun swift-format dump-configuration` erzeugt und minimal angepasst.

## Bekannte Einschränkungen

- **UI-Tests:** Laufen nicht in der lokalen Prüfkette `scripts/pruefen.sh`. Sie erfordern eine
  iOS-26-Simulator-Runtime und werden separat über `xcodebuild test -project Ausgaben.xcodeproj
  -scheme Ausgaben` ausgeführt.
- **AusgabenTests bewusst leer:** Siehe Abschnitt „AusgabenTests" oben.
- **Kein App-Icon-Artwork:** Nur der von Xcode angelegte Platzhalter in `Assets.xcassets`.
- **Fachdaten erst teilweise in der Oberfläche:** Seit P4 zeigt „Verwaltung" echte Stammdaten, seit P5
  zusätzlich „Erfassung" und „Ausgaben"; „Übersicht" und „Auswertungen" zeigen weiterhin Platzhalter –
  echte Inhalte kommen mit P9.
- **Kein Symbol-/Farbpicker mit Systemauswahl:** Die Stammdatenverwaltung bietet eine kuratierte,
  feste Auswahl an SF-Symbolen und Farben (`Ausgaben/Verwaltung/StammdatenAuswahl.swift`), keinen
  vollständigen Systempicker – für den MVP-Umfang bewusst ausreichend.
- **`AusgabenPersistenzTests` benötigt `--no-parallel`:** siehe Abschnitt „Prüfkette" oben und
  [`persistenz-schema.md`](persistenz-schema.md).
- **`AusgabeRepository.suchen(...)` filtert nur den Papierkorb-Status auf SQL-Ebene vor**, alle
  übrigen Filterfelder danach in Swift (siehe [`persistenz-schema.md`](persistenz-schema.md),
  „Nicht Teil dieses Pakets"). Für die P3-Testdatenmengen unproblematisch; keine
  Leistungsmessung gegen den K14-Referenzbestand in diesem Paket.
- **`.accessibilityIdentifier(...)` auf einem `VStack`-Container kann Kind-Identifier überschreiben**
  (P5, per `app.debugDescription` verifiziert): Ein Identifier direkt auf `ErfassungAnsicht`s äußerem
  `VStack` überschrieb dort u. a. den Identifier des Betragsfelds und des „Weitere Details"-Buttons,
  obwohl beide einen eigenen `.accessibilityIdentifier(...)` trugen. Ein `List`/`Form`-Container ist
  davon nicht betroffen – seine Zeilen bleiben eigenständige Accessibility-Elemente (z. B.
  `einrichtung.ansicht`). Faustregel: Identifier möglichst nah am Zielelement setzen, nicht als
  „Wrapper" über einen Container mit bereits eigenständig identifizierten Kindern.
- **`.sheet(isPresented:)` mit separatem `Bool` + optionalem Zustand ist bei Listenzeilen unzuverlässig**
  (P5, `AusgabenListeAnsicht`): Ein Button setzte in einer Zeile sowohl eine `Ausgabe?`-Auswahl als
  auch das Sichtbarkeits-Flag; der präsentierte Bearbeiten-Dialog blieb dabei vereinzelt leer, weil
  SwiftUI den Sheet-Inhalt auswertete, bevor die zugehörige Ausgabe im selben Zustands-Update sichtbar
  war. `.sheet(item:)` mit einer `Identifiable`-Auswahl (Anzeige und Inhalt an denselben Wert gebunden)
  behebt das strukturell.
- ~~Verwaister Händler bei abgebrochener Neuanlage (P5, Opus-Review-Befund B-4)~~ **behoben in der
  P5-Nachbesserung (Runde 2 des Folgeauftrags, entspricht Runde 3 des Opus-Reviews in
  `docs/reviews/`):** `ErfassungDetailAnsicht.speichern()` speicherte einen freien
  Händlertext ursprünglich über einen eigenen `HaendlerRepository.speichern(...)`-Aufruf, bevor die
  Ausgabe selbst gespeichert wurde – schlug Letzteres fehl, blieb der Händler bestehen. Seit der
  Nachbesserung schreibt `AusgabeErfassung.speichern(_:neuerHaendler:heute:)` (siehe
  [`repository-vertraege.md`](repository-vertraege.md), „Zweite konkrete Ergänzung:
  AusgabeErfassung") Händler und Ausgabe atomar in einer Transaktion; ein Fehlschlag hinterlässt
  strukturell keinen Teilzustand mehr, kein Wiederholungsversuch nötig.
- **DatePicker-Zeitzonenkorrektur nicht empirisch unter einer westlichen Zeitzone verifiziert** (P5,
  Opus-Review-Befund B-5): `ErfassungDetailAnsicht`s `DatePicker` erhält
  `.environment(\.timeZone, TimeZone(identifier: "UTC") ?? .gmt)`, konsistent mit `Kalendertag`s
  UTC-Mitternacht-Darstellung (ADR-006). Der Ansatz ist korrekt und mit derselben Absicherung in
  `Kalendertag+Anzeige.swift` begründet, aber im iOS-Simulator (UTC-positive Zeitzone) verhält sich
  alter und neuer Code identisch – ein Testfall unter einer Zeitzone westlich von UTC (z. B.
  `America/Los_Angeles`) existiert nicht. Sollte P9 oder eine spätere Geräteprüfung (P11) einen
  entsprechenden Testlauf durchführen, gehört diese Zeile dann in „behoben und verifiziert".
- **Kein Dedupe-Schutz gegen ein stillschweigendes Namensduplikat bei Vorschlagsübernahme** (P5,
  Opus-Review-Befund N-1, Runde 3): `HaendlerRepository.vorschlaege(fuerEingabe:)` dedupliziert nicht
  nach Anzeigename. `ErfassungDetailUITests.testHaendlerVorschlagWirdBewusstUebernommen` prüft die
  bewusste Übernahme eines einzelnen Vorschlags, aber nicht, dass eine dritte Erfassung mit demselben
  Text nicht versehentlich einen zweiten, gleichnamigen Händler anlegt, statt den bereits bestehenden
  vorzuschlagen. Auswirkung wäre ein zusätzlicher Stammdatensatz, keine Verfälschung an der Ausgabe
  selbst – als bekannte Testlücke akzeptiert, kein Blocker.
- **Rollback-Pfad von `AusgabeErfassung.speichern(...)` beim Aktualisieren einer bestehenden Ausgabe
  nur analytisch, nicht empirisch belegt** (P5, Opus-Review-Befund N-4, Runde 3): Der Fehlerinjektionstest
  `testInjizierterFehlerHinterlaesstWederHaendlerNochAusgabeNochZaehler` deckt nur den Neuanlage-Zweig
  (Insert) ab; ein injizierter Fehlschlag beim Aktualisieren einer bereits persistierten Ausgabe-Zeile
  (Mutation statt Insert), kombiniert mit einem neuen Händler, ist ungetestet. Das Rollback-Verhalten
  von `sichernMitRollback()`/`context.rollback()` ist unabhängig von Insert vs. Update (dieselbe
  `ModelContext`-Ebene), das Risiko ist deshalb gering – als bekannte Testlücke akzeptiert.
- **Externer Zielordner-Export mit 14-Tage-Erinnerung fehlt (ADR-007 §4.5, P6-Akzeptanzmatrix,
  Entscheidung 3):** bewusst zurückgestellte Folgearbeit. Die lokalen JSON-Sicherungsstände (P6,
  `Ausgaben/Sicherung/SicherungenAnsicht.swift`, „Jetzt sichern"/Teilen über `ShareLink`/
  `.fileExporter`) sind die notwendige Grundlage dafür (dieselbe `SicherungsDatei`), aber die
  einmalige Ordnerauswahl in der Dateien-App, ein sicherheitsbezogenes Lesezeichen und die
  nicht-blockierende 14-Tage-Erinnerung selbst sind nicht Teil dieses Pakets.
~~Genuiner UUID-Gleichstand-Konflikt beim Zusammenführen-Import nicht per XCUITest reproduzierbar~~
  **korrigiert (P6-Fix-Commit, Opus-Review-Befund B-2):** Eine frühere Fassung dieses Punkts behauptete,
  ein echter Merge-Konflikt sei über einen reinen Black-Box-UI-Test nicht erzeugbar, weil lokale UUIDs
  und `geraeteID`/`revision` zur Laufzeit vergeben würden. Das war sachlich falsch und wurde durch die
  unabhängige Opus-Prüfung widerlegt: `zusammenfuehrenSchreiben` schreibt die Änderungskennung einer
  „neu"/„aktualisiert" klassifizierten Fassung **unverändert** aus der importierten Datei (ADR-009
  §4.4/§4.5). Ein erster Import einer Testdatei mit fest hartkodierter `id`/`revision`/`geraeteID`
  hinterlässt lokal exakt diese Kennung; ein zweiter Import derselben `id`/`revision` mit abweichender
  `geraeteID` trifft danach garantiert auf `Vorrang.konflikt` – vollständig deterministisch, ohne
  Kenntnis einer zur Laufzeit zufällig vergebenen lokalen ID. `SicherungImportUITests.
  testFortfahrenIstBeiUnentschiedenemKonfliktGesperrt` nutzt genau diese zwei-Schritt-Konstruktion und
  belegt sowohl die gesperrte „Fortfahren"-Schaltfläche bei offenem Konflikt als auch, dass ein Abbruch
  währenddessen keinen neuen Sicherungsstand hinterlässt.
- **Betrags-Validierungsmeldungen liegen nicht in `Localizable.xcstrings`** (P5-Nachbesserung Runde 3,
  Runde 4 des Opus-Reviews, Restrisiko aus der Review-Antwort): `GeldbetragFehler.localizedDescription`
  liefert fest kodierte deutsche Literale direkt aus `Geldbetrag.swift`. Für den einsprachigen MVP
  bewusst so belassen (eine einzige Quelle statt zweier, siehe oben) – der String-Katalog ist damit
  aber nicht mehr das vollständige Inventar benutzersichtbarer Texte und müsste bei einer künftigen
  Mehrsprachigkeit eigens berücksichtigt werden.

## Nächste Schritte

- **P1a (abgeschlossen):** Geld- und Zeitkern (ADR-006: `Geldbetrag`, `Kalendertag`, `Uhr`).
- **P1b (abgeschlossen):** Erste Entitäten (`Ausgabe`, `Kategorie`, `Unterkategorie`, `Haendler`,
  `Zahlungsquelle`, `EntitaetsMetadaten`, `Aenderungskennung`) unter `Sources/AusgabenDomain/Entitaeten/`.
  Repository-Protokolle bewusst nicht enthalten – eigenes, späteres Paket vor P3, sobald die
  Abfragebedürfnisse aus P5–P9 feststehen.
- **P2 (abgeschlossen):** `Ausgaben.xcodeproj` manuell angelegt, Navigationsgerüst mit den fünf
  F-24-Bereichen, deutscher String-Katalog, echte XCUITest-Abdeckung der Navigation.
- **Vorpaket zu P3 (abgeschlossen):** Repository-Protokolle unter `Sources/AusgabenDomain/Repositories/`
  – je ein Protokoll für die fünf P1b-Entitäten, Vergabe der Änderungskennung nach ADR-009 §4.3
  (`Aenderungskennungsvergabe`), Installationszustand (ADR-009 §4.2). Details in
  [`repository-vertraege.md`](repository-vertraege.md). Kein SwiftData, keine Grabsteine/Merge (P6),
  keine geräteübergreifende Transaktionsschnittstelle (bewusst zurückgestellt, siehe dort).
- **P3 (abgeschlossen):** `AusgabenPersistenz` mit SwiftData – implementiert die
  Repository-Protokolle aus dem Vorpaket (`SwiftDataSpeicher`), zwei Schemaversionen mit explizitem
  Migrationsplan, ein dauerhafter Fixture-Store für `SchemaV1` sowie Persistenz- und
  Migrationstests. Details in [`persistenz-schema.md`](persistenz-schema.md). Weiterhin nicht
  enthalten: Grabsteine/Merge (P6), CloudKit (P13), UI-Anbindung (P4/P5).
- **P4 (abgeschlossen):** Standardkategorien und Einrichtungsablauf (`StammdatenEinrichtung`,
  `Sources/AusgabenDomain/Einrichtung/`), `AusgabenPersistenz` als App-Target-Abhängigkeit verdrahtet,
  echte Stammdatenverwaltung (Kategorien, Unterkategorien, Zahlungsquellen: anlegen, umbenennen,
  archivieren/entarchivieren, sortieren) unter `Ausgaben/Verwaltung/`, überspringbarer
  Einrichtungsablauf unter `Ausgaben/Einrichtung/` (F-01). Weiterhin nicht enthalten: einmalige
  Ausgaben und Schnellerfassung (P5), Papierkorb/Backup/Import (P6).
  **P4-Nachbesserung (Opus-Review, siehe `docs/reviews/`):** Der Abschluss der Ersteinrichtung
  (Standardkategorien + im Ablauf gewählte Zahlungsquellen) ist über `ErsteinrichtungAbschluss`
  atomar – entweder vollständig gespeichert oder vollständig verworfen, siehe
  [`repository-vertraege.md`](repository-vertraege.md), Abschnitt „Erste konkrete Ergänzung:
  ErsteinrichtungAbschluss".
  **P9.1 Schritt 5 (Ersteinrichtung entfällt):** Der überspringbare Einrichtungsbildschirm
  (`Ausgaben/Einrichtung/`, `EinrichtungAnsicht`) entfällt vollständig. `StammdatenEinrichtung`
  bleibt bestehen und wird direkt aus `AusgabenApp.initialisieren()` mit der Zahlungsquelle „Bar"
  (als Standard markiert) aufgerufen, bevor die Wurzelansicht erscheint – bei bereits vorhandenem
  Kategorienbestand ein garantiertes No-op (I-11).
  **P9.1 Schritt 7 (Händlerlogos, ADR-011):** Neue Domänenbausteine
  `Repositories/HaendlerLogoSpeicher.swift` (Vertrag) und
  `Repositories/DateibasierterHaendlerLogoSpeicher.swift` (Umsetzung auf
  `Foundation`/`FileManager`/`CryptoKit`, ohne SwiftData), `Erfassung/LogoZuschnitt.swift` (reine
  Zuschnittsmathematik, R-6), `Erfassung/LogoKompression.swift` (Qualitätskaskade 0,8 → einmalig
  0,6 → Ablehnung), `Entitaeten/HaendlerAnzeige.swift` (Fallbackkette E-7 als reine Regel) und
  `Einrichtung/HaendlerLogoBereinigung.swift` (Verwaiste, T-33; einziger Aufruf im App-Start).
  Neu im App-Ziel unter `Ausgaben/Verwaltung/`: `HaendlerLogoAufbereiter.swift` (UIKit – dekodieren,
  zuschneiden, 512er-JPEG; enthält bewusst keine eigene Regel), `HaendlerLogoZuschnittAnsicht.swift`
  (`PhotosPicker`-Ausschnitt mit Verschieben/Zoomen) und `HaendlerDarstellung.swift`
  (`HaendlerDarstellung` als zentraler Darstellungsbaustein plus `HaendlerZeile` für die
  Verwaltungsliste). `AppRepositories` erhält `haendlerLogos`. Die Bilddateien liegen unter
  `Application Support/Haendlerlogos/` samt den Arbeitsverzeichnissen `.eingehend/` und `.vorherig/`
  – Details in [`persistenz-schema.md`](persistenz-schema.md).
  **P9.1 Schritt 8 (Sicherung mit Händlerlogos, Formatversion 2, ADR-007 §4.6a):** Neu unter
  `Sources/AusgabenDomain/Sicherung/`: `HaendlerLogoFassung.swift` (ein Logo in der Sicherungsdatei),
  `HaendlerLogoImportPruefung.swift` (reine Eingangsprüfung je Eintrag) und
  `HaendlerLogoImportAblauf.swift` (der Vier-Phasen-Ablauf; der Datenbankschreibvorgang wird ihm als
  Closure übergeben, damit die Phasenreihenfolge strukturell gilt). `SicherungsDatei` erhält
  `haendlerLogos` und die Formatversion 2, `ExportErzeugung` liefert nun ein `ExportErgebnis` aus
  Datei **und** Logo-Befunden. Neu im App-Ziel: `Ausgaben/Sicherung/LogoFehlerBericht.swift` – die
  namentliche, vollständige Darstellung der Befunde in Sicherungs- und Importansicht.
  **Abschlusskorrektur (Opus-Review B-13, B-8, B-10):** Der Abgleich aus Phase 4 liegt als eigener
  reiner Baustein `Sicherung/HaendlerLogoAbgleich.swift` vor und wird von **beiden** Aufrufern
  genutzt – vom Import und von der neuen `Einrichtung/HaendlerLogoStartpruefung.swift`, die beim
  App-Start jede Händlerzeile mit Deskriptor gegen ihre Datei prüft und einen nicht mehr benötigten
  Rückstellbestand entfernt. Ihr Ergebnis hält `Ausgaben/Infrastruktur/LogoStartbefund.swift` und
  zeigt es in der Sicherungsansicht namentlich an.
- **P5 (abgeschlossen):** Zwei-Schritt-Erfassung einmaliger Ausgaben (F-02, F-04, F-09) unter
  `Ausgaben/Erfassung/` (`ErfassungAnsicht`, `ErfassungDetailAnsicht`, `RueckgaengigZustand`/
  `RueckgaengigBanner`) sowie eine einfache, chronologische Ausgabenliste mit Bearbeiten-Einstieg
  unter `Ausgaben/AusgabenListe/`. Neue Fachlogik unter `Sources/AusgabenDomain/Erfassung/`
  (`Schnellkategorien`, `AusgabenNutzungszaehler`). `Kategorie` erhält das Feld `istAngeheftet`
  (F-04 „angeheftete Favoriten") samt `SchemaV3`-Migration (`AusgabenPersistenz`) und
  Anheften/Lösen in der Stammdatenverwaltung. Details in [`systemuebersicht.md`](systemuebersicht.md)
  und [`persistenz-schema.md`](persistenz-schema.md). Weiterhin nicht enthalten: Papierkorb-Oberfläche,
  Backup/Import (P6), durchsuchbare/filterbare Ausgabenliste (F-20, P9), wiederkehrende Ausgaben (P7/P8).
  **P5-Nachbesserung Runde 2 (gezielter Folgeauftrag nach dem Opus-Review, entspricht Runde 3 des
  Opus-Reviews, siehe `docs/reviews/`):**
  Der zuvor nur retry-sichere, aber nicht atomare Zwei-Schritt-Ablauf „freien Händler speichern, dann
  Ausgabe speichern" (Befund B-4) ist durch `AusgabeErfassung.speichern(_:neuerHaendler:heute:)`
  ersetzt – ein neuer Händler und die Ausgabe entstehen jetzt in genau einer Transaktion, siehe
  [`repository-vertraege.md`](repository-vertraege.md), „Zweite konkrete Ergänzung:
  AusgabeErfassung". Ergänzend: Persistenz-Fehlerinjektionstests
  (`AusgabeErfassungPersistenzTests.swift`) sowie echte XCUITests für einen vollständigen
  Bearbeiten-Ablauf (Datum, Unterkategorie, Zahlungsquelle, Notiz gemeinsam geändert und über
  erneutes Öffnen verifiziert), bewusstes Übernehmen eines Händler-Vorschlags und die strukturelle
  Verhinderung ungültiger Betrags-/Datumszustände (`ErfassungDetailUITests.swift`).
  **P5-Nachbesserung Runde 3 (gezielte Ergänzung nach Commit `b964bf0`, entspricht Runde 4 des
  Opus-Reviews in `docs/reviews/`):** Ungültige Betrags-/Datumszustände bleiben strukturell gesperrt
  (Aktionen deaktiviert), zeigen zusätzlich aber unmittelbar im Formular eine sichtbare,
  deutschsprachige, konkrete Fehlermeldung – nicht erst nach einem fehlgeschlagenen Speicherversuch
  (löst den zuvor unter „Offener Punkt" dokumentierten Auslegungsvorbehalt zu B-14 auf). Betrag:
  `Ausgaben/Erfassung/BetragValidierung.swift` liest die Meldung aus `GeldbetragFehler.localizedDescription`
  (einzige Quelle für Wertebereich/Format bleibt `Geldbetrag.swift`) und zeigt sie mit rund 500 ms
  Verzögerung unter dem Betragsfeld (`ErfassungAnsicht`, `ErfassungDetailAnsicht`, Bezeichner
  `erfassung(.detail).betrag.fehlermeldung`) – die Verzögerung verhindert, dass eine flüchtig ungültige
  Zwischeneingabe wie „12," vor „12,50" als Fehlalarm aufblitzt (Opus-Review-Befund B-19); die Sperre der
  Aktionen selbst bleibt unverzögert. Ein leeres Betragsfeld im Detailformular bleibt bewusst ohne
  sichtbare Meldung gesperrt (kein „ungültiger", sondern ein „noch nicht befüllter" Zustand,
  Opus-Review-Befund N-13). Datum: Da der `DatePicker` eine zukünftige Auswahl bereits strukturell
  verhindert (kein tatsächlich erreichbarer Fehlerzustand), erklärt ein dauerhafter Hinweistext
  (`erfassung.detail.datum.hinweis`) die Einschränkung statt einer bedingten Meldung. Details und Tests
  in `docs/reviews/p5-einmalige-ausgaben-und-schnellerfassung.md`, „Runde 4".
- **P6 (abgeschlossen):** Papierkorb und Grabsteine für Ausgaben mit automatischer 30-Tage-Bereinigung
  (`PapierkorbBereinigung`, läuft beim App-Start), lokale Sicherungsstände mit Aufbewahrungsregel
  (`SicherungsVerwaltung`/`DateibasierteSicherungsVerwaltung`, beide in `AusgabenDomain`, SwiftData-frei),
  automatische Migrationssicherung vor Schema-Migrationen (`AusgabenModelContainer`), vollständiger
  JSON-Export/-Import aller sechs Entitätstypen mit den Modi „vollständig wiederherstellen" und
  „zusammenführen" (`ExportErzeugung`, `ImportOrchestrierung`, `Zusammenfuehrung`,
  `ReferentielleValidierung`, `ImportSchreiber`, sämtlich in `Sources/AusgabenDomain/Sicherung/`).
  Neue Oberfläche unter `Ausgaben/Papierkorb/` und `Ausgaben/Sicherung/` (`PapierkorbAnsicht`,
  `SicherungenAnsicht`, `ImportAnsicht`), erreichbar über zwei neue Einträge in „Verwaltung".
  `SchemaV4` (`SDGrabstein`) und die zugehörige Migration in `AusgabenPersistenz`. Details in
  [`persistenz-schema.md`](persistenz-schema.md) und `docs/reviews/p6-akzeptanzmatrix.md`. Weiterhin
  nicht enthalten: externer Zielordner-Export mit 14-Tage-Erinnerung (siehe „Bekannte
  Einschränkungen" oben), CSV-Export/-Import, passwortgeschützte Exporte, wiederkehrende Ausgaben
  (P7/P8), CloudKit (P13).
- **P14:** iPad und macOS mit adaptiver Navigation.
