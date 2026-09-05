# Systemübersicht

Stand: P3 (abgeschlossen). Diese Seite beschreibt die Schichten, wie sie **heute** tatsächlich existieren –
keine Ausblicke ohne Grundlage in einer angenommenen ADR. Der geplante weitere Ausbau steht in
[`projektstruktur.md`](projektstruktur.md) unter „Nächste Schritte".

## Vorhandene Schichten

```
┌─────────────────────────────────────────────────────────────┐
│ AusgabenDomain (Sources/AusgabenDomain/)                    │
│                                                             │
│ Basistypen/                                                 │
│  ├─ Geldbetrag              ganzzahlige Cent, EUR           │
│  ├─ Kalendertag             lokales Datum, ohne Uhrzeit     │
│  ├─ Kalenderzeitraum        Start/Ende, eingeschlossen      │
│  ├─ Auswertungszeitraumart  F-18-Zeitraumarten              │
│  ├─ Auswertungszeitraum     Auflösung + Vorperiode (K11)    │
│  ├─ Wiederholungsintervall  Einheit + Vielfaches            │
│  ├─ Terminanker             Wochentag/Tag/Monat+Tag         │
│  ├─ Uhr / SystemUhr / TestUhr                               │
│  └─ KalenderProvider / SystemKalenderProvider               │
│                                                             │
│ Entitaeten/                                                 │
│  ├─ EntitaetsMetadaten       id/erstelltAm/geaendertAm/     │
│  │                           Aenderungskennung (Kap. 5)     │
│  ├─ Aenderungskennung        revision + geraeteID (ADR-009) │
│  ├─ Ausgabe / Herkunft       F-02, Kap. 5, K10              │
│  ├─ Kategorie                F-06, F-07                     │
│  ├─ Unterkategorie           F-06                           │
│  ├─ Haendler                 F-05, K12                      │
│  └─ Zahlungsquelle           F-08                           │
│                                                             │
│ Repositories/                                               │
│  ├─ EntitaetMitMetadaten     mitMetadaten(_:) je Entität    │
│  ├─ Installationszustand /   geraeteID, lokalerZaehler,     │
│  │  InstallationszustandSpeicher  ADR-009 §4.2              │
│  ├─ Aenderungskennungsvergabe  Vergaberegel ADR-009 §4.3    │
│  ├─ Kategorie-/Unterkategorie-/Haendler-/Zahlungsquelle-/   │
│  │  AusgabeRepository (Protokolle)  F-05, F-06, F-08, F-20  │
│  ├─ AusgabenFilter / AusgabenSortierung  F-17, F-20, UC-09  │
│  └─ StammdatenLoeschFehler / UnterkategorieSpeichernFehler  │
│                                                             │
│ AusgabenDomainInfo            Infrastrukturnachweis (P0)    │
└─────────────────────────────────────────────────────────────┘
                              ▲
                              │
┌─────────────────────────────────────────────────────────────┐
│ AusgabenPersistenz (Sources/AusgabenPersistenz/, seit P3)    │
│                                                               │
│ Schema/     SchemaV1, SchemaV2, AusgabenMigrationPlan,       │
│             AktuellesSchema (Typaliase)                      │
│ Mapping/    Domäne <-> SwiftData, je Entität                 │
│ SwiftDataSpeicher   actor, implementiert alle sechs           │
│                     Repository-Protokolle + Speicher         │
│ AusgabenModelContainer  In-Memory-/Datei-Container-Fabrik    │
└─────────────────────────────────────────────────────────────┘
                              ▲
                              │ lokale Package-Abhängigkeit (in der Oberfläche noch ungenutzt, s. u.)
┌─────────────────────────────────────────────────────────────┐
│ Ausgaben.xcodeproj – App-Target „Ausgaben" (iOS 26)          │
│                                                               │
│ AusgabenApp               Einstiegspunkt (@main)             │
│ Navigation/WurzelAnsicht  TabView, Bereich-Enum, F-24         │
│ Uebersicht/, AusgabenListe/, Erfassung/,                     │
│ Auswertungen/, Verwaltung/  je ein ContentUnavailableView    │
│ Localizable.xcstrings     deutscher String-Katalog (ADR-002) │
└─────────────────────────────────────────────────────────────┘
```

Es gibt aktuell drei Schichten: das Paket-Target `AusgabenDomain` (mit Test-Target
`AusgabenDomainTests`), seit P3 das Paket-Target `AusgabenPersistenz` (mit Test-Target
`AusgabenPersistenzTests`) und, seit P2, das App-Target `Ausgaben` im versionierten
`Ausgaben.xcodeproj` (mit `AusgabenTests` und `AusgabenUITests`). Die Repository-Protokolle für die
P1b-Entitäten sind seit dem Vorpaket zu P3 unter `Sources/AusgabenDomain/Repositories/` angelegt
(Details in [`repository-vertraege.md`](repository-vertraege.md)); ihre SwiftData-Implementierung
ist seit P3 in `AusgabenPersistenz` fertig (Details in
[`persistenz-schema.md`](persistenz-schema.md)).

## Abhängigkeitsrichtung

`AusgabenDomain` hängt von nichts außer der Swift-Standardbibliothek und `Foundation` ab.
`AusgabenPersistenz` hängt seit P3 ausschließlich von `AusgabenDomain` ab und ist das einzige
Target, das `SwiftData` importieren darf (ADR-003, ADR-010 §4.2). Das App-Target `Ausgaben` hat seit
P2 eine lokale Package-Abhängigkeit auf `AusgabenDomain` (verdrahtet im Xcode-Projekt), importiert
sie aber in keiner View – es gibt noch keine Fachdaten anzuzeigen. `AusgabenPersistenz` ist seit P3
als Produkt buildbar, im Xcode-Projekt aber noch nicht als Abhängigkeit des App-Targets verdrahtet;
das folgt mit der ersten tatsächlichen Nutzung in P4/P5. Diese Richtung – Fachdomäne ohne
Außenabhängigkeiten, die Persistenzschicht hängt nur von ihr ab, alles andere hängt von beiden, nie
umgekehrt – ist durch ADR-010 §4.2 festgelegt.

`Foundation` wird ausschließlich für `Decimal`/`Decimal.FormatStyle` (Geldformatierung),
`Calendar`/`TimeZone`/`Date` (an den beiden dokumentierten Grenzübergängen in `Kalendertag` sowie
in `KalenderProvider`/`SystemUhr`) und `LocalizedError` verwendet – nie für `SwiftUI` oder
`SwiftData`, die `AusgabenDomain` technisch gar nicht importieren kann, weil das Target diese
Abhängigkeit nicht besitzt (ADR-010 §5).

## Die Rolle der Basistypen (P1a)

Die Basistypen sind bewusst die unterste, abhängigkeitsfreie Schicht der Fachdomäne. Sie treffen
keine Entscheidungen über Ausgaben, Kategorien, Regeln oder Persistenz – sie stellen ausschließlich
die beiden Wertearten bereit, an denen eine Finanz-App laut ADR-006 am leichtesten unbemerkt falsch
wird: Geld und Zeit.

Zwei Eigenschaften machen sie zur Grundlage für alles Weitere:

- **Deterministische Testbarkeit.** Jede Kalenderoperation (Monatsende, Schaltjahr, Terminanker)
  ist eine reine Funktion auf `Kalendertag`-Werten, ohne `Date()` oder `Calendar.current`. Die
  Wiederholungslogik in P7 (Serien, Regelversionen, Erzeugung) und die Auswertungen in P9
  (Kennzahlen, Diagramme, Vergleichszeiträume) bauen direkt auf `Kalendertag`,
  `Wiederholungsintervall`/`Terminanker` und `Auswertungszeitraum` auf, statt eigene
  Kalenderarithmetik mitzubringen.
- **Injizierte Zeitabhängigkeit.** `Uhr` und `KalenderProvider` sind die einzigen legitimen
  Berührungspunkte mit der echten Systemzeit. Jede spätere Schicht, die wissen muss, was „heute"
  ist, bekommt eine `Uhr` injiziert, statt selbst auf `Date()` zuzugreifen (K13).

Ausdrücklich **nicht** Teil dieser Schicht: Repository-Protokolle sowie alles rund um Serien,
Regelversionen, Vorkommnisse, Pausen und Kündigungen aus ADR-005 – `Wiederholungsintervall` kennt
ausschließlich Kalenderarithmetik und weiß nichts von Regeln.

## Die Rolle der Entitäten (P1b)

`Entitaeten/` baut direkt auf den Basistypen auf und modelliert die ersten Domänenentitäten aus
Produktspezifikation Kapitel 5: `Ausgabe`, `Kategorie`, `Unterkategorie`, `Haendler`,
`Zahlungsquelle` sowie die geteilten Metadaten, die Kapitel 5 für jede persistierte Entität verlangt
(`EntitaetsMetadaten`: stabile UUID, Erstell-/Änderungszeitpunkt, Änderungskennung).

Drei Entwurfsentscheidungen ziehen sich durch alle sechs Typen:

- **Unveränderliche Werte mit validierenden „Wither"-Methoden statt freier Setter.** Zustandsänderungen,
  die eine Invariante berühren – vor allem „die Systemkategorie ‚Sonstiges' ist nicht archivierbar"
  (F-07) –, laufen über Methoden wie `Kategorie.archivieren()`, die dafür als einzige Stelle
  verantwortlich sind, statt dass ein Aufrufer die Invariante über einen direkten Feldzugriff
  umgehen könnte. Dasselbe Muster wie bei `Geldbetrag`/`Kalendertag` aus P1a.
- **Zwei Konstruktionspfade bei `Ausgabe`.** Der validierende `init(..., heute:)` prüft „kein
  Zukunftsdatum" (F-02); der `Codable`-Pfad prüft das ausdrücklich nicht, weil K10 verlangt, dass
  diese Regel für Bestandsdaten (z. B. nach einer zurückgestellten Geräteuhr) nicht rückwirkend gilt.
- **`Ausgabe.herkunft` bleibt ein reines Kennzeichen** (`manuell`/`wiederkehrend`) ohne Bezug zu
  Serie, Regelversion oder Vorkommnis – der Rückbezug ist laut Kapitel 5 einseitig auf
  `RecurringOccurrence` modelliert, nicht auf `Ausgabe`.

Ausdrücklich **nicht** Teil von P1b: Repository-Protokolle (eigenes, späteres Paket vor P3), die
Vergabelogik der `Aenderungskennung` (ADR-009 §4.3 – „eine Zusicherung der Repository-Schicht, nicht
des Aufrufers"), der Grabstein-Typ und Merge-/Konfliktvergleich (ADR-009 §4.5–4.8, P6/P13) sowie
alles rund um Serien, Regelversionen und Vorkommnisse aus ADR-005 (P7).

## Die Rolle der Repository-Protokolle (Vorpaket zu P3)

`Repositories/` schließt genau die in P1b offen gelassene Lücke: fünf flache Protokolle (eines je
P1b-Entität), die Vergaberegel für Änderungskennungen aus ADR-009 §4.3 als reine, testbare Funktion
(`Aenderungskennungsvergabe`) sowie der Installationszustand aus ADR-009 §4.2. Details, Begründung des
Protokollzuschnitts und die bewusst zurückgestellte geräteübergreifende Transaktionsschnittstelle
stehen in [`repository-vertraege.md`](repository-vertraege.md).

Ausdrücklich **nicht** Teil dieses Pakets: Grabstein-Typ und Merge-/Konfliktvergleich (P6/P13),
Serien/Regelversionen/Vorkommnisse (P7), jede Art von UI-Anbindung. SwiftData/`AusgabenPersistenz`
war zu diesem Zeitpunkt zurückgestellt (P3) – siehe folgender Abschnitt.

## Die Rolle der Persistenzschicht (P3)

`AusgabenPersistenz` implementiert die im Vorpaket entworfenen Repository-Protokolle gegen
SwiftData: `SwiftDataSpeicher` (ein `actor`, der alle sechs Protokolle über einen gemeinsamen
`ModelContext` erfüllt), zwei versionierte Schemata mit explizitem `SchemaMigrationPlan`, eine
Mapping-Schicht zwischen `AusgabenDomain`-Wertetypen und den SwiftData-Modellen sowie eine
`ModelContainer`-Fabrik für In-Memory- und Datei-Container. Details, Begründungen der
Abbildungsentscheidungen und die bekannte `--no-parallel`-Testeinschränkung stehen in
[`persistenz-schema.md`](persistenz-schema.md).

Zwei Entwurfsentscheidungen ziehen sich durch die gesamte Schicht:

- **Flache `UUID`-Fremdschlüssel statt SwiftData-`@Relationship`.** Referenzielle Integrität bleibt
  vollständig Aufgabe der Repository-Schicht (wie im Vorpaket zu P3 festgelegt); das Schema selbst
  bleibt dadurch trivial CloudKit-tauglich, ohne Beziehungen, Inverse oder Löschregeln zu benötigen.
- **Genau ein `ModelContext` je `SwiftDataSpeicher`-Instanz, ein `save()` je Schreibvorgang.** Das
  ist die konkrete Umsetzung der im Vorpaket verlangten Atomarität von Entität und
  `Installationszustand.lokalerZaehler`: Beide werden im selben Kontext mutiert, bevor genau einmal
  gespeichert wird; ein Fehlschlag rollt beides gemeinsam zurück.

Ausdrücklich **nicht** Teil dieses Pakets: Grabstein-Typ und Merge-/Konfliktvergleich (P6/P13),
Serien/Regelversionen/Vorkommnisse (P7), CloudKit-Anbindung (P13), jede Art von UI-Anbindung
(P4/P5), Leistungstests gegen den K14-Referenzbestand.

## Die Rolle der Oberfläche (P2)

`Ausgaben.xcodeproj` legt das Navigationsgerüst und den deutschen String-Katalog an, bevor irgendeine
Fachlogik in der Oberfläche verwendet wird.

- **Fünf Bereiche statt fünf Features.** `WurzelAnsicht` bildet exakt die in F-24 verlangte
  Navigation ab (Übersicht, Ausgaben, Erfassung, Auswertungen, Verwaltung; Standardbereich
  „Erfassung" auf dem iPhone), aber jeder Bereich zeigt einen `ContentUnavailableView`-Platzhalter.
  Die eigentlichen Inhalte entstehen erst mit den Paketen, die sie fachlich verantworten (P4, P5, P9)
  – P2 nimmt ihnen das nicht vorweg.
- **Schlüssel statt Text in der View.** Jede sichtbare Zeichenkette ist ein Katalogschlüssel
  (`"navigation.tab.uebersicht"`, `"platzhalter.erfassung.beschreibung"`, …); der tatsächliche
  deutsche Text steht ausschließlich in `Localizable.xcstrings` (ADR-002). `developmentRegion` und
  `sourceLanguage` des Projekts sind auf `de` gesetzt, nicht auf die von Xcode vorgeschlagene
  Standardeinstellung `en`.
- **Lokale Package-Abhängigkeit ohne Nutzung.** `AusgabenDomain` ist im Xcode-Projekt als
  Abhängigkeit des App-Targets verdrahtet (passend zur in `projektstruktur.md` dokumentierten
  Zielarchitektur), wird aber in P2 nirgends importiert – es gibt noch keine Fachdaten anzuzeigen.

Ausdrücklich **nicht** Teil von P2: echte Erfassungsformulare oder Kategorie-/
Zahlungsquellenverwaltung (P4/P5), Face-ID-Sperre (P10), Kategorie-Farbpalette oder Icon-Picker
(P4 ff.). SwiftData/Persistenz war zu diesem Zeitpunkt zurückgestellt (P3, siehe oben).

**Historischer Stand.** Der Abschnitt oben beschreibt bewusst den Zustand direkt nach P2 – zu diesem
Zeitpunkt zeigte tatsächlich jeder Bereich einen `ContentUnavailableView`-Platzhalter und
`AusgabenDomain` war in der Oberfläche ungenutzt. Seit P4 zeigt „Verwaltung" echte Stammdaten, seit
P5 zusätzlich „Erfassung" und „Ausgaben" (siehe folgender Abschnitt); nur „Übersicht" und
„Auswertungen" zeigen weiterhin den P2-Platzhalter, bis P9 sie füllt.

## Die Rolle der Erfassung und Ausgabenliste (P5)

Mit P5 verlassen zwei der fünf F-24-Bereiche den `ContentUnavailableView`-Platzhalterzustand aus P2:

- **`Ausgaben/Erfassung/`** – `ErfassungAnsicht` (Zwei-Schritt-Erfassung: Betrag eingeben,
  Schnellkategorie antippen speichert sofort mit heutigem Datum, F-02/F-04) und
  `ErfassungDetailAnsicht` (vollständiges Formular für Datum, Kategorie, Unterkategorie, Händler mit
  Vorschlägen, Zahlungsquelle, Notiz – sowohl für „Weitere Details" bei der Neuanlage als auch für
  das Bearbeiten einer bestehenden Ausgabe, F-09). `RueckgaengigZustand`/`RueckgaengigBanner` bilden
  das 6-Sekunden-Rückgängig-Fenster ab, unabhängig von der konkreten Aktion (Neuanlage oder
  Bearbeitung).
- **`Ausgaben/AusgabenListe/`** – `AusgabenListeAnsicht`, eine nach Datum absteigend sortierte,
  bewusst filter- und suchlose Liste aktiver Ausgaben als Bearbeiten-Einstieg. Die durchsuchbare,
  filterbare Liste (F-20) bleibt P9 vorbehalten, das denselben Filterkontext auch für Kennzahlen und
  Diagramme braucht (K11/UC-09) – siehe `projektstruktur.md`.
- **`Sources/AusgabenDomain/Erfassung/`** – `Schnellkategorien` (reine, deterministische
  Priorisierung: angeheftete Kategorien vor Nutzungshäufigkeit, F-04), `Schnellhaendler` (P9.1
  Schritt 9, E-12: dieselbe Priorisierung nach Nutzungshäufigkeit, aber mit eigener, engerer
  Kandidatenregel – nicht archiviert, gesetzte, vorhandene und nicht archivierte Standardkategorie –
  und ohne Anheften, höchstens vier Plätze in einer eigenen Zeile, konkurriert nicht mit den bis zu
  acht Kategorieplätzen) und `AusgabenNutzungszaehler` (reine Zählfunktion über bereits geladene
  Ausgaben, seit Schritt 9 auch je Händler). Alle drei ohne Persistenzzugriff, wie alle übrigen
  Basistypen/Entitäten dieser Schicht.
- **`Kategorie.istAngeheftet`** (F-04 „angeheftete Favoriten") mit `SchemaV3`-Migration in
  `AusgabenPersistenz` sowie Anheften/Lösen in der bestehenden Stammdatenverwaltung
  (`KategorieDetailAnsicht`). Details in [`persistenz-schema.md`](persistenz-schema.md).

Ausdrücklich **nicht** Teil von P5: Papierkorb-Oberfläche, Backup/Import (P6), durchsuchbare/
filterbare Ausgabenliste (F-20, P9), wiederkehrende Ausgaben (P7/P8).

## Prüfkette

Siehe [`projektstruktur.md`](projektstruktur.md) für die vollständige Beschreibung von
`scripts/pruefen.sh`. Kurzfassung: Formatprüfung, Build im Swift-6-Modus mit
Warnungen-als-Fehler, Tests (Swift Testing, seit P3 mit `--no-parallel` wegen einer bekannten
SwiftData-Testeinschränkung), Architekturprüfung (kein `Date()`/`Calendar.current` in `Sources/`).
Deckt weiterhin nur `Sources/`/`Tests/` ab, nicht das App-Target – Build und XCUITest von
`Ausgaben.xcodeproj` laufen separat über `xcodebuild` (ADR-010 §6).
