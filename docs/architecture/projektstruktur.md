# Projektstruktur der Ausgaben-Tracking-App

## Überblick

Das Projekt folgt der in ADR-010 festgelegten Aufbaustruktur: Eine SwiftPM-Bibliothek für die Fachlogik (AusgabenDomain), die auf dem Mac ohne Simulator testbar ist, und ein separates Xcode-App-Projekt für die Benutzeroberfläche (`Ausgaben.xcodeproj`, seit Paket P2).

## Verzeichnisstruktur

```
app_coding_test/
├── Package.swift                  # SwiftPM-Paketdefinition
├── Sources/
│   └── AusgabenDomain/            # Wertetypen, Entitäten, Fachlogik, Repositories/ (Protokolle)
├── Tests/
│   └── AusgabenDomainTests/       # Unit-Tests (Swift Testing)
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
│   ├── AusgabenApp.swift           # Einstiegspunkt (@main)
│   ├── Navigation/WurzelAnsicht.swift  # TabView über die fünf Bereiche aus F-24
│   ├── Uebersicht/, AusgabenListe/, Erfassung/, Auswertungen/, Verwaltung/  # je ein Platzhalter-View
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
- **Abhängigkeiten:** AusgabenDomain (lokale Package-Abhängigkeit, `relativePath = .` im Xcode-Projekt), AusgabenPersistenz (ab P3). In P2 noch ungenutzt – es gibt noch keine Fachdaten zum Anzeigen; die Abhängigkeit ist gemäß dieser Tabelle bereits verdrahtet.
- **Inhalt:** `WurzelAnsicht` (TabView, `Bereich`-Enum) mit den fünf Bereichen aus F-24 – Übersicht, Ausgaben, Erfassung, Auswertungen, Verwaltung. Auf dem iPhone startet die App im Bereich Erfassung. Jeder Bereich zeigt bislang ausschließlich einen `ContentUnavailableView`-Platzhalter, keine Fachdaten.
- **Lokalisierung:** `Localizable.xcstrings`, Deutsch als `sourceLanguage`/`developmentRegion`. Views referenzieren ausschließlich Schlüssel (z. B. `"navigation.tab.uebersicht"`), keine literalen deutschen Texte (ADR-002).
- **Testebene:** XCUITest gegen iOS-26-Simulator-Runtime (nicht in der schnellen Schleife, siehe `docs/testing/README.md`)

### AusgabenTests (App-Unit-Testtarget)

Vom Xcode-Projektassistenten zusammen mit `AusgabenUITests` angelegt, absichtlich ohne Testfälle: App-eigene Fachlogik existiert nicht, alle Fachlogik-Tests laufen in `AusgabenDomainTests`. Bleibt leer, bis das App-Target selbst Logik enthält, die nicht in `AusgabenDomain` gehört.

### AusgabenUITests (App-UI-Testtarget)

XCUITest gegen die echte Oberfläche, iOS-26-Simulator erforderlich. Seit P2: Erreichbarkeit aller fünf Bereiche, Standardbereich „Erfassung" auf dem iPhone, Wechsel zwischen Bereichen, Startperformance. Läuft nicht in `scripts/pruefen.sh` (ADR-010 §6).

### AusgabenPersistenz (Paket-Target, ab P3)

- **Inhalt:** SwiftData-Umsetzung der Repository-Protokolle aus AusgabenDomain
- **Abhängigkeiten:** AusgabenDomain
- **Plattformböden:** Werden mit Paket P3 entschieden, abhängig von SwiftData-Anforderungen

## Plattformböden und ihre Begründung

**AusgabenDomain:** iOS 18, macOS 14

- Die reine Fachlogik benötigt keine neueren APIs.
- Ein konservativer Boden hält die Optionen für zukünftige Nutzungen offen.
- Der Mac-Host für Tests muss keine iOS-26-exklusiven APIs verwenden.

**AusgabenPersistenz (ab P3):** Wird mit Paket P3 entschieden, abhängig von den SwiftData-Anforderungen zu diesem Zeitpunkt.

**App-Target (Ausgaben, ab P2):** iOS 26

- ADR-001 legt iOS 26 verbindlich fest.
- Keine Rückwärtskompatibilität zu älteren iOS-Versionen ist wirtschaftlich sinnvoll.

## Prüfkette (`scripts/pruefen.sh`)

Die Prüfkette läuft auf der lokalen macOS-Umgebung und deckt die Fachlogik ab, nicht die Oberfläche. Eine Persistenzschicht existiert noch nicht (ab P3). Sie wird vor jedem Git-Commit ausgeführt.

### Schritte (in dieser Reihenfolge)

1. **Formatprüfung** (`xcrun swift-format lint --strict --recursive Sources Tests`)
   - Prüft Einrückung (4 Leerzeichen) und Zeilenlänge (120).
   - Muss bestehen, bevor ein Commit erfolgt.

2. **Build** (`swift build -Xswiftc -warnings-as-errors`)
   - Übersetzt AusgabenDomain im Swift-6-Sprachmodus.
   - `swiftSettings: [.swiftLanguageMode(.v6)]` in Package.swift.
   - Die Warnungsfreiheit wird über das Compiler-Flag `-Xswiftc -warnings-as-errors` im Prüfskript erzwungen, nicht in Package.swift.

3. **Tests** (`swift test -Xswiftc -warnings-as-errors`)
   - Führt alle Tests in AusgabenDomainTests aus.
   - Swift Testing (`import Testing`, nicht XCTest).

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
- **Keine Fachdaten in der Oberfläche:** Alle fünf Bereiche zeigen Platzhalter; echte Inhalte kommen
  mit P4 (Verwaltung), P5 (Erfassung, Ausgaben), P9 (Übersicht, Auswertungen).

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
- **P3:** AusgabenPersistenz mit SwiftData – implementiert die Repository-Protokolle aus dem Vorpaket.
- **P14:** iPad und macOS mit adaptiver Navigation.
