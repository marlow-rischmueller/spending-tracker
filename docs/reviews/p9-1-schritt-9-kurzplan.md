# P9.1 Schritt 9 – Kurzplan: Händler-Schnellzugriffe

Basis: `docs/reviews/p9-1-akzeptanzmatrix.md` E-12, S-3, I-2, I-3, T-01 bis T-05, T-07, T-16, T-17,
T-37. Ausgangs-Commit `156d155`.

## Vorhandener Code (Grundlage)

- `Sources/AusgabenDomain/Erfassung/Schnellkategorien.swift` – Vorlage für die neue reine Funktion.
- `Sources/AusgabenDomain/Erfassung/AusgabenNutzungszaehler.swift` – `zaehleKategorieNutzung(_:)`,
  wird um `zaehleHaendlerNutzung(_:)` ergänzt.
- `Sources/AusgabenDomain/Entitaeten/Haendler.swift` – `istSchnellzugriffsKandidat(standardKategorie:)`
  (Schritt 6) liefert die Kandidatenregel bereits fertig; `normalisiert(_:)` für den Tie-Break.
- `Ausgaben/Verwaltung/HaendlerDarstellung.swift` – `HaendlerDarstellung`-View (Logo/Symbol/
  `storefront`-Fallback, E-7), wird unverändert wiederverwendet.
- `Ausgaben/Erfassung/ErfassungAnsicht.swift` – `ErfassungInhaltAnsicht`: enthält bereits
  `schnellkategorienRaster`, `schnellkategorienNeuBerechnen()`, `wirdGespeichert`-Sperre,
  `rueckgaengig`-Mechanik.
- `Sources/AusgabenDomain/Erfassung/AusgabeErfassung.swift` – vorhandener Schreibpfad
  `speichern(_:neuerHaendler:heute:)`, wird mit `neuerHaendler: nil` aufgerufen (bestehender Händler).
- `Ausgaben/Infrastruktur/AppRepositories.swift` – `haendler`, `haendlerLogos`, `ausgabeErfassung`
  bereits verdrahtet.

## Kleinste Änderung

1. **Neu:** `Sources/AusgabenDomain/Erfassung/Schnellhaendler.swift` – `Schnellhaendler.auswahl(...)`,
   `standardMaxAnzahl = 4`, Kandidaten über `Haendler.istSchnellzugriffsKandidat(standardKategorie:)`,
   Tie-Break Nutzung → `Haendler.normalisiert(anzeigename)` → `metadaten.id.uuidString`.
2. **Ergänzt:** `AusgabenNutzungszaehler.zaehleHaendlerNutzung(_:)` – analog zur Kategorie-Zählung,
   Ausgaben mit `haendlerID == nil` werden übersprungen.
3. **Geändert:** `ErfassungAnsicht.swift` (`ErfassungInhaltAnsicht`):
   - neuer State `schnellhaendler: [Haendler]`;
   - `schnellkategorienNeuBerechnen()` lädt zusätzlich `repositories.haendler.alle(einschliesslichArchivierter: false)`
     und berechnet `schnellhaendler` aus derselben bereits geladenen `aktiveAusgaben`-Menge (kein
     zweiter Ausgaben-Fetch);
   - neuer Abschnitt `schnellhaendlerAbschnitt` unterhalb von `schnellkategorienRaster`, eigene
     Beschriftung, eigenes Raster mit bis zu 4 Plätzen, `HaendlerDarstellung` + Name je Kachel,
     `accessibilityIdentifier("erfassung.schnellhaendler.<uuid>")`;
   - `schnellhaendlerAntippen(_:)` konstruiert `Ausgabe` mit `kategorieID = haendler.standardKategorieID`
     und `haendlerID = haendler.metadaten.id`, ruft `repositories.ausgabeErfassung.speichern(ausgabe,
     neuerHaendler: nil, heute:)` – derselbe `wirdGespeichert`-Guard wie bei Kategorien.
4. **Neuer Lokalisierungsschlüssel** `erfassung.haendler.titel` = „Händler“ in
   `Ausgaben/Localizable.xcstrings` (kanonische Form über `xcstrings_werkzeug.py normalisieren`).

## Tests

- `Tests/AusgabenDomainTests/Erfassung/SchnellhaendlerTests.swift` (neu): T-01 bis T-05.
- `Tests/AusgabenDomainTests/Erfassung/AusgabenNutzungszaehlerTests.swift` (erweitert): T-07.
- `AusgabenUITests/ErfassungUITests.swift` (erweitert): T-37 (Händler anlegen, Schnellzugriff,
  Tap speichert Händler+Kategorie+Standardquelle in genau einer Ausgabe), Nachweis, dass die
  Kategorie-Schnellaktionen durch die Händlerzeile weder verschwinden noch Plätze abgeben, sowie ein
  K12-Nachweis, dass eine Kategorie-Schnellaktion trotz sichtbarer Händlerzeile keinen Händler setzt.
- T-16 (Kandidatenfilter gegen Persistenz) ist durch
  `HaendlerRepositoryPersistenzTests.testSchnellzugriffsKandidatenfilterGegenPersistenz` bereits
  abgedeckt – keine Duplizierung.
- T-17 wird strukturell durch den unveränderten `schnellkategorieAntippen`-Pfad (keine
  Händlerreferenz) plus den neuen UI-Nachweis oben belegt.

## Dokumentation

- `docs/testing/README.md`: neuer Abschnitt „P9.1 Schritt 9“.
- `docs/architecture/systemuebersicht.md`: Ergänzung zu `Sources/AusgabenDomain/Erfassung/` um
  `Schnellhaendler`.

## Kein Scope-Erweiterungsbedarf erkannt

Keine Änderung an Architektur, Repository-Verträgen, Persistenz, Schema oder
Datenintegritätsregeln nötig – kein Opus-Rat erforderlich.
