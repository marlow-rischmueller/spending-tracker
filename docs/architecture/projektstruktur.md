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
│   └── AusgabenPersistenz/         # SwiftData-Umsetzung der Repository-Protokolle (ab P3)
├── Tests/
│   ├── AusgabenDomainTests/        # Unit-Tests (Swift Testing)
│   └── AusgabenPersistenzTests/    # Persistenz-/Integrationstests + Migrationstests (ab P3)
├── .swift-format                  # Formatierungskonfiguration
├── scripts/
│   └── pruefen.sh                 # Lokale Prüfkette (bash)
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
│   ├── Einrichtung/                # Überspringbarer Einrichtungsablauf, F-01 (ab P4)
│   ├── Verwaltung/                 # Stammdatenverwaltung: Kategorien, Unterkategorien,
│   │                               # Zahlungsquellen, F-06/F-07/F-08 (ab P4)
│   ├── Uebersicht/, AusgabenListe/, Erfassung/, Auswertungen/  # je ein Platzhalter-View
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
- **Inhalt:** `WurzelAnsicht` (TabView, `Bereich`-Enum) mit den fünf Bereichen aus F-24 – Übersicht, Ausgaben, Erfassung, Auswertungen, Verwaltung. Auf dem iPhone startet die App im Bereich Erfassung. Seit P4 zeigt „Verwaltung" echte Stammdaten (Kategorien, Unterkategorien, Zahlungsquellen) sowie beim ersten Start den überspringbaren Einrichtungsablauf (F-01); Übersicht, Ausgaben, Erfassung und Auswertungen zeigen weiterhin einen `ContentUnavailableView`-Platzhalter.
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
- **Fachdaten erst teilweise in der Oberfläche:** Seit P4 zeigt „Verwaltung" echte Stammdaten; die
  übrigen vier Bereiche zeigen weiterhin Platzhalter – echte Inhalte kommen mit P5 (Erfassung,
  Ausgaben), P9 (Übersicht, Auswertungen).
- **Kein Symbol-/Farbpicker mit Systemauswahl:** Die Stammdatenverwaltung bietet eine kuratierte,
  feste Auswahl an SF-Symbolen und Farben (`Ausgaben/Verwaltung/StammdatenAuswahl.swift`), keinen
  vollständigen Systempicker – für den MVP-Umfang bewusst ausreichend.
- **`AusgabenPersistenzTests` benötigt `--no-parallel`:** siehe Abschnitt „Prüfkette" oben und
  [`persistenz-schema.md`](persistenz-schema.md).
- **`AusgabeRepository.suchen(...)` filtert nur den Papierkorb-Status auf SQL-Ebene vor**, alle
  übrigen Filterfelder danach in Swift (siehe [`persistenz-schema.md`](persistenz-schema.md),
  „Nicht Teil dieses Pakets"). Für die P3-Testdatenmengen unproblematisch; keine
  Leistungsmessung gegen den K14-Referenzbestand in diesem Paket.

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
- **P14:** iPad und macOS mit adaptiver Navigation.
