# P9.1 Schritt 6 – Kurzplan: Händlerverwaltung ohne Logo

Geprüfter Stand: `420f9f5` (Schritt 5, `APPROVED`, geschlossen). Bezug:
`docs/reviews/p9-1-akzeptanzmatrix.md`, Zeile „6": „Händlerverwaltung ohne Logo: Bereich,
Standardkategorie, Symbole, Archivierung", Pflichttests T-15, T-16, T-38; Invarianten E-1, I-1, I-2,
I-4.

Kein neues Akzeptanzmatrix-Dokument – dieser Kurzplan ist der Prüfkontext für Schritt 6, analog
`p9-1-schritt-5-kurzplan.md`.

## Ausgangslage (bereits vorhanden, unverändert genutzt)

Domäne, Persistenz und Repository-Vertrag für `Haendler` existieren bereits vollständig seit
Schritt 3 (`Sources/AusgabenDomain/Entitaeten/Haendler.swift`,
`Sources/AusgabenDomain/Repositories/HaendlerRepository.swift`,
`Sources/AusgabenPersistenz/HaendlerRepository+SwiftDataSpeicher.swift`,
`Sources/AusgabenPersistenz/Mapping/HaendlerMapping.swift`): Anzeigename, optionale
`standardKategorieID` (reine Vorbelegung, I-1/E-1), optionales `symbol` **oder** `logo` (nie beides,
I-4), `archiviert`. `speichern(_:heute:)` lehnt eine unbekannte `standardKategorieID` bereits mit
`HaendlerSpeichernFehler.standardKategorieUnbekannt` ab. Es gibt **keine** UI dafür – das ist der
gesamte Scope von Schritt 6. Kein Schema-, Domänen- oder Persistenzvertrags-Wechsel nötig.

## Umfang

1. **Händlerbereich in der Verwaltung.** Neue `Section` in `VerwaltungAnsicht.swift` (analog
   Kategorien/Zahlungsquellen: `ForEach` über geladene Händler, `StammdatenZeile` als Listenzeile
   – Symbol/Name/archiviert sind bereits generisch, keine Änderung an `StammdatenZeile` nötig),
   Kopfzeile mit „Neu"-Schaltfläche wie die bestehenden Bereiche
   (`verwaltung.haendler.neu.schaltflaeche`). Lädt über `repositories.haendler.alle(...)`,
   respektiert den bestehenden `nurAktiveAnzeigen`-Umschalter. Kein `onMove`/Sortierung – die
   Matrix nennt für Händler keine Reihenfolge, `Haendler` trägt kein `sortierung`-Feld.
2. **Anlegen/Bearbeiten.** Neue eigene `HaendlerFormularAnsicht.swift` statt Erweiterung von
   `StammdatenFormularAnsicht` (deren Doku-Kommentar „ohne Kenntnis der konkreten Entität"
   ausdrücklich festschreibt) – Name, Symbolgitter (reuse `StammdatenAuswahl.symbole`, identisches
   Kachel-Muster), Standardkategorie-Auswahl (Picker über `repositories.kategorien.alle(...)`,
   nicht-archivierte Kategorien, mit explizitem „keine" als Vorgabe – niemals eine automatische
   Vorbelegung, E-1). Speichert über `repositories.haendler.speichern(_:heute:)`; ein
   `standardKategorieUnbekannt`-Fehler (kann bei gleichzeitiger Archivierung der gewählten Kategorie
   in einem anderen Bildschirm auftreten) erscheint als verständliche deutsche Fehlermeldung, das
   Formular bleibt offen (bestehendes Muster aus `StammdatenFormularAnsicht.speichern()`).
3. **Standardkategorie ändern/entfernen.** Im neuen `HaendlerDetailAnsicht.swift` (analog
   `ZahlungsquelleDetailAnsicht`, aber ohne deren Nachfolge-/Übergabe-Logik – die gibt es für
   Händler nicht, da kein „genau eine aktive Standardquelle"-Invariant existiert): Anzeige der
   aktuellen Standardkategorie (oder „keine"), Bearbeiten-Schaltfläche öffnet dasselbe
   `HaendlerFormularAnsicht` vorbelegt, „entfernen" setzt `standardKategorieID` explizit auf `nil`
   und speichert. Ändern/Entfernen schreibt ausschließlich die Händlerzeile – bestehende `Ausgabe`n
   bleiben unverändert (I-1, bereits Repository-Vertrag, hier nur UI-seitig genutzt, nicht erneut
   geprüft).
4. **Symbol wählen bei vorhandenem Logo.** Kein Bestandshändler kann in Schritt 6 ein Logo
   bekommen (Logo-Dateiverwaltung ist ausgeschlossen), aber ein importierter/Bestands-Händler kann
   bereits eines tragen. Der Domänen-Initialisierer erzwingt `symbol == nil || logo == nil` (I-4).
   Entscheidung (reversibel, dokumentiert statt Rückfrage, siehe unten): Das Formular zeigt bei
   vorhandenem Logo einen Hinweistext statt des Symbolgitters und lässt Name/Standardkategorie
   weiterhin änderbar – ein Symbol lässt sich nur wählen, nachdem in einer späteren
   Logo-Verwaltungs-Iteration das Logo entfernt wurde. Kein neuer Lösch-/Ersetzungspfad für Logos in
   Schritt 6.
5. **Archivieren/Entarchivieren.** Einfacher Umschalt-Button wie bei Kategorie/Zahlungsquelle
   (`stammdaten.archivieren`/`stammdaten.entarchivieren`), keine Nachfolgelogik nötig. Ändert
   ausschließlich `archiviert`, lässt bestehende Ausgaben unverändert.
6. **Schnellzugriffs-Kandidatenregel (I-2), nur die Regel – keine UI.** Neue kleine, reine
   Domänenfunktion (Vorschlag: `Haendler.istSchnellzugriffsKandidat(standardKategorie:)` in
   `Haendler.swift`, nimmt die bereits aufgelöste `Kategorie?` entgegen statt selbst nachzuschlagen)
   die genau I-2 abbildet: `!archiviert && standardKategorieID != nil && standardKategorie != nil
   && !standardKategorie.archiviert`. Keine Schnellzugriffs-Oberfläche, kein Ranking – ausdrücklich
   aus Schritt 9 zurückgestellt.

## Explizit nicht Teil von Schritt 6

Händlerlogos, Fotomediathek, Zuschnitt, Bilddateien, Backup-Formatänderung, Schnellzugriffs-UI,
Händlerauswertung, Reihenfolge/Sortierung der Händlerliste, Migration/Schema-Änderungen.

## Tests

| ID | Vorhanden? | Vorgehen |
|---|---|---|
| T-15 | Ja, als Vertragstest in `HaendlerRepositoryVertragsTests.swift` (Domänenebene, gegen Fake) | Matrix führt T-15 unter „10.2 Persistenz". Ergänze denselben Fall in `HaendlerRepositoryPersistenzTests.swift` gegen echten `SwiftDataSpeicher`, damit der Persistenzbeleg existiert, nicht nur der Vertragsbeleg. |
| T-16 | Nein | Neuer Test in `HaendlerRepositoryPersistenzTests.swift` (oder neue Datei `HaendlerSchnellzugriffsKandidatTests.swift`): echter Store, Fälle archivierte Kategorie/archivierter Händler/fehlende Standardkategorie/gültiger Kandidat, geprüft über `Haendler.istSchnellzugriffsKandidat(standardKategorie:)` gegen aus der Persistenz geladene Werte. Ausdrücklich **kein** Ranking, keine Erfassungs-Anbindung. |
| T-38 | Nein | Neuer Test (Persistenzebene reicht, da reiner Repository-Vertrag: Ändern der `standardKategorieID` lässt jede bestehende `Ausgabe.kategorieID` unverändert) – analog T-14 (existiert bereits für dasselbe Muster), als Ergänzung dort oder in `HaendlerRepositoryPersistenzTests.swift`. |

Zusätzliche gezielte UI-Tests (neue Datei `HaendlerUITests.swift`, Muster wie
`StandardZahlungsquelleUITests.swift`/`VerwaltungUITests.swift`, `UI_TESTS_IN_MEMORY_SPEICHER`,
`UI_TESTS_AUTOFOKUS_DEAKTIVIERT` wo eine App-Instanz frisch startet, Scroll-Ausweich für Zeilen
unterhalb der bekannten Lazy-List-Grenze):
- Händler anlegen (mit und ohne Standardkategorie), Name-Pflichtfeld-Validierung.
- Standardkategorie setzen, ändern, entfernen – jeweils mit konkreter Feldprüfung, nicht nur
  Text-Vorhandensein.
- Symbol wählen/ändern.
- Archivieren/Entarchivieren, inkl. Sichtbarkeit im `nurAktiveAnzeigen`-Filter.
- Abbrechen im Formular lässt den vorherigen Zustand unverändert (kein Schreibvorgang ausgelöst).
- Fehlerfall: Speichern mit leerem Namen zeigt die vorhandene Validierungsmeldung, kein Datensatz
  entsteht.

## Opus-Konsultation/-Review

Nach aktueller Einschätzung berührt Schritt 6 keine neuen riskanten Schreibpfade: Alle
Persistenzoperationen (`speichern`, `alle`, `finden`, `loeschen`) sind bestehender, bereits
geprüfter Repository-Vertrag (Schritt 3/4-Review). Die einzige neue Domänenlogik ist die reine,
zustandslose I-2-Kandidatenregel. Vorgesehen: Sonnet-Selbstprüfung (Tests + Diff) genügt, **kein**
automatischer weiterer Opus-Review. Eine gezielte gerichtete Opus-Konsultation ist nur vorgesehen,
falls sich beim Implementieren von Punkt 4 (Symbol bei vorhandenem Logo) herausstellt, dass die
oben getroffene Entscheidung nicht ausreicht bzw. tatsächlich Logo-Verwaltungscode berührt werden
müsste – dann `REPLAN_REQUIRED` dokumentieren und stoppen, statt selbst zu entscheiden.

## Lokalisierung/Dokumentation

Neue Schlüssel unter `verwaltung.haendler.*`, `haendler.*` (Formular, Detail, Standardkategorie,
Symbol-Hinweis bei Logo) in `Localizable.xcstrings`, normalisiert über
`scripts/xcstrings_werkzeug.py normalisieren`. `docs/testing/README.md` erhält einen Abschnitt zu
`HaendlerUITests.swift` analog den bestehenden Einträgen. `docs/01_produktspezifikation_und_entwicklungsplan.md`/
`docs/architecture/projektstruktur.md` erhalten die neuen Dateien in der Verzeichnisübersicht.

## Prüfung vor Abschluss

Betroffene Domänen-/Persistenztests gezielt, Simulator-Build, neue `HaendlerUITests.swift` sowie
jede bestehende UI-Testklasse mit konkret nachgewiesener Berührung (neue Section in
`VerwaltungAnsicht.swift` verschiebt ggf. wieder nachfolgende Zeilen – `VerwaltungUITests.swift`
sowie die Verwaltungslisten-Navigationstests aus Schritt 5 gezielt gegenprüfen). Einmal
vollständige Prüfkette (`scripts/pruefen.sh`) vor dem Abschlusscommit, System ruhig, kein
paralleler Simulator-/Build-Load, Log gesichert.
