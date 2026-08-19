# P6-Akzeptanzmatrix: Papierkorb, Backup und JSON

- Version: 1.0
- Status: Entwurf, vor Implementierung – fester Prüfkontext für den späteren Opus-Gesamtreview
  (CLAUDE.md §8 „Akzeptanzmatrix und gebündelte Nachbesserung")
- Basis-Commit: `940bf0a` (P5 abgeschlossen)
- Bezug: F-10, F-21, F-22, UC-08, UC-10, ADR-003 §4/§6, ADR-004 §4, ADR-007, ADR-009,
  Spezifikations-Review K5, K5a, K6, K6a, K7

Architekturentscheidungen für dieses Paket sind vom Benutzer getroffen und hier bindend (keine
erneute Diskussion in der Implementierung):

1. Grabsteine existieren in P6 **ausschließlich für `Ausgabe`**. Keine Grabsteine für Stammdaten.
2. Die automatische Sicherung vor einer Schema-Migration (ADR-003 §4) gehört verbindlich in P6.
3. Externer Zielordner-Export mit 14-Tage-Erinnerung (ADR-007 §4.5) gehört **nicht** in P6 –
   bewusst zurückgestellte Folgearbeit (siehe „Nicht-Scope").

---

## 1. Ziel

- Papierkorb für `Ausgabe` mit automatischer 30-Tage-Bereinigung und Grabsteinen (F-10, K5, K5a).
- Lokale Sicherungsstände mit Aufbewahrungsregel (F-22, ADR-007 §4.3/§4.4).
- Automatische Sicherung vor einer Schema-Migration (ADR-003 §4).
- Vollständiger JSON-Export **aller** Entitätstypen: Kategorien, Unterkategorien, Händler,
  Zahlungsquellen, Ausgaben (inkl. Papierkorb) und Ausgaben-Grabsteine (F-21, ADR-007 §4.1).
- Sicherer JSON-Import mit den Modi „vollständig wiederherstellen" und „zusammenführen" in
  fester Reihenfolge – Datei lesen, Wirkungsübersicht, Konfliktentscheidungen, finale
  Bestätigung, angeheftete Vorab-Sicherung, genau ein atomarer Import-Schreibvorgang –, mit
  referentiell vollständigem Schreibplan (keine Ausgabe verweist nach dem Import auf eine
  fehlende Kategorie, Unterkategorie, einen fehlenden Händler oder eine fehlende
  Zahlungsquelle), sichtbarer Konfliktentscheidung und korrekten Änderungskennungen (F-21,
  ADR-007 §4.6/§4.7, ADR-009).

## 2. Scope

### 2.1 Domäne (`AusgabenDomain`)

- `EntitaetsTyp`: Enum aller fünf Entitätstypen (Kategorie/Unterkategorie/Haendler/
  Zahlungsquelle/Ausgabe). Dient der `Grabstein`-Typisierung; P6 erzeugt ausschließlich
  `.ausgabe`-Grabsteine (Entscheidung 1), das Feld existiert trotzdem als vollständige Aufzählung,
  weil ein Grabstein laut ADR-009 §4.7 diese Angabe strukturell trägt und ein künftiges P13 sie
  lesen können muss, ohne den Typ zu ändern.
- `Grabstein`: `id: UUID` (= ID der gelöschten Ausgabe), `entitaetsTyp: EntitaetsTyp` (immer
  `.ausgabe` in P6), `aenderungskennung: Aenderungskennung`. `Codable`, Teil des Exportformats.
- `AusgabeRepository.endgueltigLoeschen(ausgabeID:heute:) -> Grabstein` (neue Protokollmethode):
  löscht die Ausgabe-Zeile endgültig und legt im selben Speichervorgang einen Grabstein mit neu
  vergebener Änderungskennung an (ADR-009 §4.3 „endgültiges Löschen" ist eine lokale fachliche
  Änderung). Wirft `PapierkorbFehler.nichtImPapierkorb`, wenn die Ausgabe nicht zuvor per
  `geloescht(am:)` in den Papierkorb verschoben wurde, und `PapierkorbFehler.nichtGefunden`, wenn
  die ID unbekannt ist.
- `GrabsteinRepository`: `alle() -> [Grabstein]`, `finden(id:) -> Grabstein?`. Kein öffentliches
  `speichern` für beliebige Aufrufer – Grabsteine entstehen ausschließlich über
  `endgueltigLoeschen(...)` (lokale Bereinigung) oder über den Import-Schreiber (empfangene
  Fassung, ADR-009 §4.4).
- `PapierkorbBereinigung`: reiner Domain-Orchestrator (analog `StammdatenEinrichtung`) –
  `bereinigen(ausgabeRepository:heute:) async throws -> Int` sucht `nurPapierkorb: true`, filtert
  auf `geloeschtAm.differenzInTagen(zu: heute) >= 30` und ruft je Treffer
  `endgueltigLoeschen(...)`. Kein Batch-Transaktions-Anspruch über alle Treffer hinweg (siehe
  Invariante 13) – läuft beim App-Start (Kleinere Präzisierung, Spezifikations-Review).
- `SicherungsEintrag`: `id: UUID`, `erstelltAm: Kalendertag`, `sequenz: Int` (installationsweit
  monoton, stabile Ordnung bei mehreren Sicherungen am selben Tag), `grund: SicherungsGrund`
  (`.manuell`, `.vorImport`), `dateiname: String`, `formatVersion: Int`, `angeheftet: Bool`.
- `SicherungsVerwaltung`: Protokoll **und** dateibasierte Standardimplementierung direkt in
  `AusgabenDomain` (nur `Foundation`/`FileManager`, keine SwiftData-Abhängigkeit – erfüllt ADR-007
  §6 „unabhängig von SwiftData testbar", mit einem temporären Verzeichnis in Tests statt gegen
  `Application Support`). Methoden: `alle() -> [SicherungsEintrag]`,
  `anlegen(daten:grund:formatVersion:heute:) -> SicherungsEintrag` (schreibt Datei + Manifest,
  wendet danach die Aufbewahrungsregel an), `anheften(id:)`/`loesen(id:)`, `daten(fuer:) -> Data`,
  `loeschen(id:)`. Manifest liegt als eigene JSON-Datei neben den Sicherungsdateien, außerhalb der
  SwiftData-Datenbank (ADR-007 §4.3).
- `SicherungsDatei`: Kopf (`formatVersion: Int`, `erstelltAm: Kalendertag`, `appVersion: String`,
  `geraeteID: UUID` – rein informativ, siehe Invariante 4) + Inhalt (`kategorien: [Kategorie]`,
  `unterkategorien: [Unterkategorie]`, `haendler: [Haendler]`, `zahlungsquellen: [Zahlungsquelle]`,
  `ausgaben: [Ausgabe]` inklusive Papierkorb-Einträgen, `ausgabenGrabsteine: [Grabstein]`).
  `Codable`. `aktuelleFormatVersion` als benannte Konstante.
- `ExportErzeugung`: liest alle sechs Repository-Bestände **vollständig** (inkl. archivierter
  Stammdaten, Papierkorb-Ausgaben, Grabsteine) und baut eine `SicherungsDatei`.
- `Aenderungsfassung`-Protokoll (`id: UUID`, `aenderungskennung: Aenderungskennung`) –
  Konformität für `Kategorie`, `Unterkategorie`, `Haendler`, `Zahlungsquelle` (über `metadaten`),
  `Grabstein` (direkt) sowie `AusgabeFassung` (Summentyp `.ausgabe(Ausgabe)`/`.grabstein(Grabstein)`
  für die Ausgabe/Grabstein-Sonderbehandlung nach ADR-009 §4.7/§4.8).
- `Vorrang` (`.eingehend`, `.lokal`, `.gleich`, `.konflikt`) + reine Funktion
  `vorrang(lokal:eingehend:) -> Vorrang` – wortgetreue Umsetzung der ADR-009-§4.5-Tabelle,
  ausschließlich auf `Aenderungskennung` operierend (typunabhängig, daher sowohl für
  Stammdaten-Fassungen als auch für `AusgabeFassung` wiederverwendbar).
- `Zusammenfuehrung.zusammenfuehren<F: Aenderungsfassung>(lokal: [F], eingehend: [F]) ->
  ZusammenfuehrungsErgebnis<F>`: generische, reine Vergleichsfunktion über Listen, keyed nach
  `id`. Ergebnis: `neu`, `aktualisiert` (eingehend gewinnt), `unveraendert` (lokal gewinnt oder
  identische Änderung), `konflikte: [Konflikt<F>]`. Fünf Aufrufe (vier Stammdatentypen +
  `AusgabeFassung`) bilden zusammen den vollständigen Merge-Vergleich – kein generisches
  Transaktions- oder Repository-Protokoll, nur reine Listenverarbeitung.
- `ImportWirkungsUebersicht`: modusabhängig. Bei `vollstaendigWiederherstellen`: Anzahl aktueller
  Datensätze je Typ, Anzahl in der Datei, Erstellungszeitpunkt und Formatversion der Datei – **keine**
  Konfliktangabe (ADR-007 §4.6). Bei `zusammenfuehren`: je Typ (inkl. Ausgaben-Grabsteine) die
  Zählung neu/aktualisiert/unverändert sowie die Liste der `Konflikt<F>`.
- `KonfliktEntscheidung`: `.lokaleBehalten`, `.eingehendeUebernehmen`, `.beideBehalten`. Bei
  `.beideBehalten` erzeugt eine typspezifische Funktion (`ImportKonfliktAnwendung`, kein generischer
  Mechanismus) eine Kopie der eingehenden Fassung mit **neuer UUID** und sichtbarer Markierung:
  Namenssuffix „ (Import-Duplikat)" bei den vier benannten Stammdatentypen, Notiz-Suffix
  „[Import-Duplikat]" bei `Ausgabe` (bei `nil`/leerer Notiz wird die Markierung selbst zur Notiz).
- `ImportOrchestrierung`: Domain-Service, der aus lokalem Bestand + `SicherungsDatei` die
  `ImportWirkungsUebersicht` berechnet und – nach Übergabe aller Konfliktentscheidungen – den
  finalen `ZusammenfuehrungsSchreibplan` baut (siehe unten). Prüft `formatVersion` vor jeder
  anderen Verarbeitung (Invariante 10) und erzwingt die feste Ablaufreihenfolge Datei lesen →
  Wirkungsübersicht → Konfliktentscheidungen → finale Bestätigung → Vorab-Sicherung →
  Schreibvorgang (Invariante 2/3): Weder eine Sicherung noch ein Schreibvorgang sind vor einer
  vollständigen, referentiell geprüften finalen Bestätigung erreichbar.
- `ReferentielleValidierung`: reine Funktion, prüft für den jeweils final feststehenden Bestand
  je Ausgabe – unabhängig davon, ob sie unverändert bleibt oder neu/aktualisiert/
  konfliktaufgelöst (inklusive „beide behalten") in den Bestand gelangt –, dass `kategorieID`
  sowie die optionalen `unterkategorieID`/`haendlerID`/`zahlungsquelleID` auf tatsächlich
  vorhandene Datensätze desselben finalen Bestands zeigen. Ist `unterkategorieID` gesetzt, prüft
  sie zusätzlich, dass deren `elternKategorieID` exakt der `kategorieID` derselben Ausgabe
  entspricht – eine vorhandene, aber fachlich falsch zugeordnete Unterkategorie ist ebenso ein
  Ablehnungsgrund wie eine fehlende Referenz. Unabhängig von jeder Ausgabe prüft sie außerdem für
  **jede** Unterkategorie im finalen Bestand, dass deren `elternKategorieID` auf eine im finalen
  Bestand vorhandene Kategorie zeigt – auch eine von keiner Ausgabe referenzierte, „verwaiste"
  Unterkategorie mit fehlender Elternkategorie ist ein Ablehnungsgrund. Bei „vollständig
  wiederherstellen" ist der Prüfrahmen ausschließlich der Dateiinhalt selbst (kein lokaler
  Fallback, da der Bestand vollständig ersetzt wird) und die Prüfung läuft unmittelbar nach dem
  Einlesen der Datei; bei „zusammenführen" ist der Prüfrahmen der lokale Bestand vereinigt mit
  allen gewinnenden/neuen Fassungen aus der Datei, geprüft unmittelbar nach Abschluss aller
  Konfliktentscheidungen. In beiden Fällen liegt die Prüfung strikt vor der Vorab-Sicherung und
  vor jeder Schreiboperation. Wirft `ImportFehler.haengendeReferenzen([...])` für fehlende
  Ausgabe-Referenzen, `ImportFehler.unterkategorieGehoertNichtZurKategorie([...])` für den
  Eltern-Mismatch bei einer von einer Ausgabe referenzierten Unterkategorie sowie
  `ImportFehler.unterkategorieOhneKategorie([...])` für eine Unterkategorie ohne vorhandene
  Elternkategorie (unabhängig von einer referenzierenden Ausgabe), je mit den beteiligten IDs –
  Grundlage für deutsche, handlungsorientierte Meldungen (u. a. „Die Datei verweist auf fehlende
  Kategorien, Händler oder Zahlungsquellen. Der Import wurde nicht durchgeführt. Bitte prüfen
  Sie, ob die Datei vollständig ist.", „Die Datei enthält eine Ausgabe, deren Unterkategorie zu
  einer anderen Kategorie gehört. Der Import wurde nicht durchgeführt. Bitte prüfen Sie die
  Datei auf Unstimmigkeiten." und „Die Datei enthält eine Unterkategorie ohne zugehörige
  Kategorie. Der Import wurde nicht durchgeführt. Bitte prüfen Sie die Datei auf
  Unstimmigkeiten.").
- `ZusammenfuehrungsSchreibplan`: konkrete, nicht generische P6-Struktur – Listen je Typ zum
  Upsert (neu ∪ aktualisiert ∪ konfliktaufgelöst), `ausgabenLoeschen: [UUID]` (lokale Ausgabe-Zeilen,
  die durch eine eingehende, gewinnende Grabstein-Fassung ersetzt werden), `grabsteine: [Grabstein]`
  (Upserts), sowie `hoechsteGesehenRevision: Int64` (Maximum über **alle** eingehenden Revisionen,
  auch verlierende – ADR-009 §4.4).
- `ImportSchreiber`-Protokoll (in `AusgabenDomain` deklariert, Begründung wie
  `ErsteinrichtungAbschluss`/`AusgabeErfassung`: konkrete, eng zugeschnittene P6-Operation, **kein**
  generisches `inTransaktion { ... }`):
  ```swift
  protocol ImportSchreiber: Sendable {
      func vollstaendigWiederherstellen(_ datei: SicherungsDatei, heute: Kalendertag) async throws
      func zusammenfuehrenSchreiben(_ plan: ZusammenfuehrungsSchreibplan, heute: Kalendertag) async throws
  }
  ```

### 2.2 Persistenz (`AusgabenPersistenz`)

- `SchemaV4`: sechs unveränderte Modelle aus `SchemaV3` (SwiftData verlangt eine eigene
  Deklaration je `VersionedSchema`) + neu `SDGrabstein` (`id: UUID`, `entitaetsTyp: String`,
  `revision: Int64`, `geraeteID: UUID` – alle mit CloudKit-tauglichem Vorgabewert, ADR-004 §4).
  Migration `SchemaV3` → `SchemaV4`: `.lightweight` (rein additiv, keine
  Datenwert-Transformation an bestehenden Zeilen).
- `GrabsteinMapping.swift`: `domaene(_ sd: SDGrabstein) -> Grabstein`,
  `schreibeFachfelder(_:_:)`, analog den bestehenden fünf Mapping-Dateien.
- `SwiftDataSpeicher` + `GrabsteinRepository`.
- `SwiftDataSpeicher.endgueltigLoeschen(ausgabeID:heute:)`: prüft `geloeschtAm != nil` **vor**
  jeder Kontextmutation, berechnet die neue Änderungskennung über `metadatenFuerSchreiben(...)`
  (gemeinsamer Installationszustand-Zähler), löscht die `SDAusgabe`-Zeile, legt die
  `SDGrabstein`-Zeile an, genau ein `sichernMitRollback()` – Muster identisch zu
  `ErsteinrichtungAbschluss`/`AusgabeErfassung`.
- `ImportSchreiber+SwiftDataSpeicher.swift`:
  - `vollstaendigWiederherstellen`: löscht alle Zeilen der sechs Entitäts-/Grabstein-Tabellen im
    Kontext, fügt den kompletten Dateiinhalt 1:1 ein – Fachfelder über die bestehenden
    `schreibeFachfelder(_:_:)`-Funktionen, Metadaten über das bestehende, bereits generische
    `schreibeMetadaten(_:_:)` **mit der aus der Datei gelesenen `EntitaetsMetadaten` unverändert**
    (kein Aufruf von `Aenderungskennungsvergabe` – Invariante 5). Hebt danach
    `SDInstallationszustand.lokalerZaehler` auf `max(aktuell, höchste Revision in der Datei über
    alle sechs Listen)` an, `geraeteID` bleibt unangetastet. Genau ein `sichernMitRollback()`.
  - `zusammenfuehrenSchreiben`: wendet den bereits vollständig aufgelösten
    `ZusammenfuehrungsSchreibplan` an – Upserts (find-or-create je Zeile, Fachfelder + Metadaten
    unverändert aus der Fassung), `ausgabenLoeschen` als `context.delete(...)`, Grabstein-Upserts.
    Hebt `lokalerZaehler` auf `max(aktuell, plan.hoechsteGesehenRevision)` an. Genau ein
    `sichernMitRollback()`.
  - Beide Methoden nutzen ausschließlich bereits vorhandene, wiederverwendete Bausteine
    (`schreibeFachfelder`, `schreibeMetadaten`, `sichernMitRollback`, `metadatenFuerSchreiben` nur
    für den Zähler-Anteil) – keine neue generische Transaktionsabstraktion.
- **Migrationssicherung vor Schema-Migration (Entscheidung 2, ADR-003 §4):**
  `AusgabenModelContainer.erzeugeProduktiv(...)` kopiert vor jedem Öffnen des produktiven
  Containers die vorhandene Store-Datei 1:1 (inkl. `-wal`/`-shm`, falls vorhanden) in eine einzelne,
  sich selbst überschreibende Datei `Application Support/Migrationssicherung/vor-oeffnen.store`
  (kein `Application Support/Sicherungen/`-Manifest-Eintrag, keine Zählung gegen die
  10-Stände/30-Tage-Regel aus F-22, kein Restore-Pfad in der Import-UI – ein reiner, technischer
  Vor-Öffnen-Schnappschuss, kein `SicherungsDatei`-Export).
  - **Warum ein roher Datei-Kopiervorgang statt eines JSON-Exports:** Ein JSON-Export vor der
    Migration würde voraussetzen, den *noch nicht migrierten* Bestand über typisierte Repositories
    zu lesen – dieselbe Schema-Erkennung, die eine Migration überhaupt erst auslöst, müsste dafür
    dupliziert werden, und ein Lesefehler während eines fehlerhaften Migrationsversuchs würde genau
    den Sicherungsversuch selbst gefährden, den er absichern soll. Eine reine Byte-Kopie der
    Store-Datei ist unabhängig vom Gelingen jeder späteren Lese-Operation.
  - **Warum überschreibend statt aufbewahrend:** Der Zweck ist ausschließlich, den Zustand
    unmittelbar vor dem aktuellen Öffnen wiederherstellen zu können, falls *dieser* Öffnen-Vorgang
    (Migration) fehlschlägt oder sich als fehlerhaft erweist. Nach einem erfolgreichen Öffnen ist
    die vorherige Kopie ohne Wert; eine unbegrenzt wachsende Historie roher Store-Kopien wäre reiner
    Ballast und stünde in keinem Bezug zur nutzerseitigen 10-Stände/30-Tage-Erwartung aus F-22, die
    sich ausdrücklich auf JSON-Sicherungsstände bezieht.
  - **Warum unconditional (nicht nur „wenn eine Migration tatsächlich ansteht")**: Das zuverlässige
    Erkennen „steht eine Migration an" vor dem Öffnen würde eigene, undokumentierte Kenntnis des
    SwiftData-internen Speicherformats voraussetzen oder einen zusätzlichen Versionsmarker
    einführen, dessen Korrektheit selbst wieder zu sichern wäre. Ein unbedingter Kopiervorgang bei
    jedem Start ist strukturell einfacher, deckt den Migrationsfall als Teilmenge korrekt ab und
    kostet nur eine zusätzliche, sich selbst überschreibende Kopie der (für eine Ein-Personen-App
    kleinen) Store-Datei je Start.
  - Gilt ausschließlich für `erzeugeProduktiv(...)`; `erzeugeInMemory()`/`erzeugeAnURL(_:)` bleiben
    unverändert (Tests kontrollieren ihre Store-Datei bereits direkt).

### 2.3 Oberfläche (`Ausgaben`-App-Target)

- **Papierkorb-Screen** (`Ausgaben/Papierkorb/PapierkorbAnsicht.swift`): Liste gelöschter Ausgaben
  (`AusgabenFilter(nurPapierkorb: true)`), Wiederherstellen-Aktion je Zeile
  (`Ausgabe.wiederhergestellt()` über `AusgabeRepository.speichern(_:heute:)` – regulärer
  Bearbeitungspfad, keine neue Repository-Methode nötig, siehe `AusgabeRepository`-Dokumentation).
  Erreichbar über einen neuen Einstieg in „Verwaltung" (F-24 belässt die fünf Haupttabs
  unverändert). Kein manuelles „jetzt endgültig löschen" – F-10 sieht ausschließlich die
  automatische 30-Tage-Bereinigung vor; diese Einschränkung ist eine kleine, reversible
  UI-Entscheidung (CLAUDE.md §13), keine offene Frage.
- **Sicherungen-Screen** (`Ausgaben/Sicherung/SicherungenAnsicht.swift`): Liste der
  Sicherungsstände (Zeitpunkt, Anlass, angeheftet-Kennzeichen), „Jetzt sichern"
  (`grund: .manuell`), Teilen der Sicherungsdatei über `ShareLink`/`fileExporter`.
- **Import-Flow** (`Ausgaben/Sicherung/ImportAnsicht.swift`), feste Reihenfolge (Invariante 2/3):
  Datei wählen (`fileImporter`) und einlesen → Datei-Validierung (Formatversion, Struktur,
  fachliche Gültigkeit jedes Datensatzes, bei „vollständig wiederherstellen" zusätzlich sofort
  die dateiinterne referentielle Vollständigkeit, `ReferentielleValidierung`) → Modus wählen
  (vollständig wiederherstellen/zusammenführen) → `ImportWirkungsUebersicht` anzeigen (inkl.
  Konfliktliste bei „zusammenführen") → je Konflikt Einzel- oder Sammelentscheidung (nie
  vorbelegt, ADR-009 §4.6) → bei „zusammenführen" nach vollständiger Entscheidung
  `ReferentielleValidierung` über den daraus resultierenden finalen Bestand → finale Bestätigung
  → zwingende, angeheftete Vorab-Sicherung → genau ein Schreibvorgang über `ImportSchreiber` →
  Ergebnisanzeige. Beide `ReferentielleValidierung`-Prüfungen liegen strikt vor der
  Vorab-Sicherung: Eine referentiell unvollständige Datei bzw. ein referentiell unzulässiger
  Schreibplan wird abgelehnt, **bevor** überhaupt eine Sicherung erzeugt wird. Ein Abbruch vor
  der finalen Bestätigung – aus welchem Grund auch immer – verändert weder den Datenbestand noch
  die Liste der Sicherungsstände, weil die Vorab-Sicherung selbst erst nach der finalen
  Bestätigung entsteht.
- Deutsche Strings in `Localizable.xcstrings`, Accessibility-Identifier nach bestehendem Muster
  (`papierkorb.*`, `sicherung.*`, `import.*`).

## 3. Nicht-Scope

- P7/P8 (wiederkehrende Ausgaben), P9 (Auswertungen/Suche/Filter-UI), P13/CloudKit.
- Generische geräteübergreifende Transaktionsschnittstelle (`inTransaktion { ... }`) –
  `ImportSchreiber` ist die für P6 tatsächlich benötigte, konkrete Ergänzung, kein Vorgriff.
- CSV-Export/-Import, passwortgeschützte Exporte (beide laut ADR-007 §7 spätere Erweiterungen).
- **Externer Zielordner-Export mit 14-Tage-Erinnerung (ADR-007 §4.5, Entscheidung 3):** bewusst
  zurückgestellte Folgearbeit. Die lokalen Sicherungsstände (dieses Paket) sind die notwendige
  Grundlage dafür (dieselbe `SicherungsDatei`), aber Ordnerauswahl, sicherheitsbezogenes Lesezeichen
  und die 14-Tage-Erinnerung selbst werden hier nicht gebaut. Wird als bekannte Lücke in
  `docs/architecture/projektstruktur.md` dokumentiert.
- Grabsteine für Stammdaten (Entscheidung 1): Kategorien/Unterkategorien/Händler/Zahlungsquellen
  bleiben beim `loeschen(...)`-Pfad ohne neue Änderungskennung und ohne Grabstein – unverändert
  gegenüber P3/P4 (dort bereits so dokumentiert und bewusst offengehalten, jetzt bewusst
  geschlossen zugunsten des engeren F-10-Wortlauts „Gelöschte **Ausgaben**").
- Manuelles endgültiges Löschen einzelner Papierkorb-Einträge vor Ablauf der 30 Tage.

## 4. Datenintegritätsinvarianten (Pflicht)

1. Jede endgültige Löschung (Papierkorb-Bereinigung) erzeugt Entität-Löschung, Grabstein-Anlage und
   Zähler-Fortschreibung in genau einer Transaktion (`endgueltigLoeschen`, ein
   `sichernMitRollback()`).
2. Kein Import hinterlässt einen Teilzustand: „vollständig wiederherstellen" und „zusammenführen"
   sind je genau **ein** `sichernMitRollback()`-Aufruf über den gesamten Entitätsumfang.
3. Die Ablaufreihenfolge ist fest und wird vom Import-Flow erzwungen: Datei lesen →
   Wirkungsübersicht → Konfliktentscheidungen → finale Bestätigung → angeheftete
   Vorab-Sicherung → genau ein atomarer Schreibvorgang. Die Vorab-Sicherung entsteht
   ausschließlich nach der finalen Bestätigung und ausschließlich, wenn die referentielle
   Validierung (Invariante 11) zu diesem Zeitpunkt bereits erfolgreich war. Schlägt die
   Sicherung selbst fehl, wird der Schreibvorgang nicht ausgeführt. Ein Abbruch vor der finalen
   Bestätigung verändert weder Datenbestand noch Sicherungsstände – es existiert kein
   Zwischenzustand, in dem bereits eine Sicherung, aber noch keine endgültige Entscheidung
   vorliegt.
4. `geraeteID` wird von keinem Import überschrieben (auch wenn die Datei eine andere `geraeteID`
   im Kopf trägt – rein informativ, ADR-007 §4.7). `lokalerZaehler` liegt nach jedem Import
   mindestens auf der höchsten importierten Revision – bei „zusammenführen" über **alle
   gesehenen**, auch verlierenden Revisionen (ADR-009 §4.4), nicht nur die übernommenen.
5. Bei „zusammenführen" gewinnt bei gleicher UUID genau eine Fassung vollständig, nie ein
   feldweises Mischen; eine übernommene fremde Fassung behält ihre Änderungskennung unverändert
   (keine Neuvergabe, `geraeteID` bleibt die des Ursprungsgeräts).
6. Gleichstand (gleiche Revision, unterschiedliche `geraeteID`) ist immer ein sichtbarer Konflikt,
   in beiden Vergleichsrichtungen (lokal↔eingehend vertauscht) mit identischem Ergebnis; keine
   stille Bevorzugung von Datei oder lokalem Bestand.
7. Eine Grabstein-Fassung gegen eine Ausgaben-Änderung bei gleicher Revision ist ein Konflikt, nie
   eine stille Löschung (ADR-009 §4.6).
8. Eine Wiederherstellung mit höherer Revision überstimmt einen lokalen Grabstein niedrigerer
   Revision (der entfernt wird); ein eingehender, älterer Grabstein löscht eine bereits
   wiederhergestellte/aktuellere lokale Ausgabe nicht erneut (ADR-009 §4.8, in beide
   Vergleichsrichtungen: lokale Wiederherstellung gegen eingehenden Grabstein **und** lokaler
   Grabstein gegen eingehende Wiederherstellung).
9. „Vollständig wiederherstellen" erzeugt **keine** Konfliktvorlage und wendet ADR-009 nicht an,
   unabhängig davon, welche Fassungen der lokale Bestand für dieselben UUIDs enthält.
10. Eine unbekannte (neuere) `formatVersion` führt zur vollständigen Ablehnung der Datei vor jeder
    anderen Verarbeitung – kein Teilimport, keine Wirkungsübersicht.
11. Referentielle Hänger dürfen nach „vollständig wiederherstellen" oder „zusammenführen" nicht
    entstehen: Jede Ausgabe im finalen Schreibplan verweist auf eine vorhandene Kategorie sowie –
    sofern gesetzt – eine vorhandene Unterkategorie, einen vorhandenen Händler und eine
    vorhandene Zahlungsquelle, jeweils bezogen auf den finalen Bestand nach Anwendung des
    Schreibplans. Ist zusätzlich `unterkategorieID` gesetzt, muss deren `elternKategorieID`
    exakt der `kategorieID` derselben Ausgabe entsprechen – eine vorhandene, aber falsch
    zugeordnete Unterkategorie ist kein gültiger Zustand. Unabhängig davon muss **jede**
    Unterkategorie im finalen Bestand – auch eine, die keine Ausgabe referenziert – mit ihrer
    `elternKategorieID` auf eine im finalen Bestand vorhandene Kategorie zeigen; eine
    „verwaiste" Unterkategorie ohne vorhandene Elternkategorie ist ebenfalls kein gültiger
    Zustand. Ist eine dieser drei Bedingungen nach der Datei-Validierung (bei „vollständig
    wiederherstellen") bzw. nach Abschluss aller Konfliktentscheidungen (bei „zusammenführen")
    nicht erfüllt, wird der gesamte Import mit einer deutschen, handlungsorientierten Meldung
    abgelehnt, **bevor** eine Vorab-Sicherung erzeugt oder eine Schreiboperation ausgeführt wird
    (`ReferentielleValidierung`, `ImportFehler.haengendeReferenzen`/
    `ImportFehler.unterkategorieGehoertNichtZurKategorie`/
    `ImportFehler.unterkategorieOhneKategorie`). Das Schema selbst trägt weiterhin keine harte
    Fremdschlüssel-Zusicherung (ADR-004 §4) – die Prüfung ist bewusst Aufgabe der
    Import-Orchestrierung, nicht der Datenbank.
12. Aufbewahrungsregel für JSON-Sicherungsstände: mehr als 10 Stände oder älter als 30 Tage werden
    bereinigt, außer angeheftet; die unmittelbare Vor-Import-Sicherung ist immer angeheftet und wird
    nie automatisch bereinigt (ADR-007 §4.4).
13. Die Papierkorb-Bereinigung ist idempotent und über mehrere Läufe robust gegen Teilausfall: Jede
    einzelne `endgueltigLoeschen`-Operation ist für sich atomar; bricht die Sammel-Bereinigung nach
    einigen erfolgreichen Einzeloperationen ab (z. B. App wird beendet), bleibt kein
    Doppel-Grabstein und keine doppelt vergebene Revision zurück – der nächste App-Start holt die
    verbleibenden fälligen Einträge unverändert nach (analog zur Idempotenz-Anforderung an die
    wiederkehrende Erzeugung, ADR-005).
14. Die Migrationssicherung (Abschnitt 2.2) entsteht **vor** dem Öffnen des produktiven Containers,
    unabhängig davon, ob eine Migration tatsächlich stattfindet, und überschreibt ausschließlich
    ihre eigene, einzelne Vorgängerdatei – sie nimmt weder an der 10-Stände/30-Tage-Regel noch am
    Manifest der JSON-Sicherungsstände teil.

## 5. Fehlerfälle (Pflicht)

- Import: unbekannte/neuere `formatVersion` → vollständige Ablehnung, deutsche Fehlermeldung.
- Import: strukturell fehlerhafte/unvollständige Datei (JSON-Parse-Fehler, fehlende Pflichtfelder,
  fachlich ungültiger Datensatz wie leerer Kategoriename) → Ablehnung vor jeder Schreiboperation.
- Import (vollständig wiederherstellen): Datei ist strukturell/fachlich gültig, aber referentiell
  unvollständig (z. B. eine Ausgabe referenziert eine `kategorieID`, die in derselben Datei nicht
  enthalten ist) → Ablehnung durch `ReferentielleValidierung` direkt nach der Datei-Validierung,
  vor der Wirkungsübersicht und vor jeder Sicherung.
- Import (zusammenführen): Der final aufgelöste Schreibplan enthält eine Ausgabe – neu,
  aktualisiert oder aus einer „beide behalten"-Konfliktentscheidung hervorgegangen –, deren
  referenzierte Kategorie/Unterkategorie/Händler/Zahlungsquelle weder lokal noch im übrigen
  Schreibplan vorhanden ist → Ablehnung durch `ReferentielleValidierung` nach Abschluss aller
  Konfliktentscheidungen, vor der finalen Bestätigung, vor jeder Sicherung.
- Import (vollständig wiederherstellen): Datei ist strukturell/fachlich gültig und alle
  referenzierten Stammdaten existieren, aber eine Ausgabe trägt eine `unterkategorieID`, deren
  `elternKategorieID` von der `kategorieID` derselben Ausgabe abweicht → Ablehnung durch
  `ReferentielleValidierung` direkt nach der Datei-Validierung, vor der Wirkungsübersicht und vor
  jeder Sicherung.
- Import (zusammenführen): Der final aufgelöste Schreibplan enthält eine Ausgabe – neu,
  aktualisiert oder konfliktaufgelöst –, deren `unterkategorieID` auf eine im finalen Bestand
  zwar vorhandene, aber einer anderen Kategorie zugeordnete Unterkategorie zeigt → Ablehnung
  durch `ReferentielleValidierung` nach Abschluss aller Konfliktentscheidungen, vor der finalen
  Bestätigung, vor jeder Sicherung.
- Import (vollständig wiederherstellen): Die Datei enthält eine Unterkategorie, die von keiner
  Ausgabe referenziert wird, deren `elternKategorieID` aber auf keine in der Datei enthaltene
  Kategorie zeigt → Ablehnung durch `ReferentielleValidierung` direkt nach der
  Datei-Validierung, vor der Wirkungsübersicht und vor jeder Sicherung.
- Import (zusammenführen): Der finale Bestand enthält eine – neue, aktualisierte,
  konfliktaufgelöste oder unverändert lokal belassene – Unterkategorie ohne referenzierende
  Ausgabe, deren `elternKategorieID` auf keine im finalen Bestand vorhandene Kategorie zeigt →
  Ablehnung durch `ReferentielleValidierung` nach Abschluss aller Konfliktentscheidungen, vor
  der finalen Bestätigung, vor jeder Sicherung.
- Import: Abbruch vor der finalen Bestätigung (Person entscheidet nicht alle Konflikte / bricht
  ab, oder eine der beiden `ReferentielleValidierung`-Prüfungen lehnt ab) → keine
  Schreiboperation, weder Datenbestand noch Liste der Sicherungsstände verändert; da die
  Vorab-Sicherung laut fester Reihenfolge (Invariante 2/3) erst **nach** der finalen Bestätigung
  entsteht, existiert in diesem Fall noch gar keine Vorab-Sicherung, die bestehen bleiben könnte.
- Import: zwingende Vorab-Sicherung schlägt fehl (z. B. kein Speicherplatz, nach der finalen
  Bestätigung, vor dem Schreibvorgang) → Import wird nicht ausgeführt.
- Import: injizierter Speicherfehler beim finalen `sichernMitRollback()` (beide Modi) → weder
  Entitäten noch `lokalerZaehler` verändert (Fehlerinjektionstest wie
  `TransaktionsFehlerinjektionTests`/`ErsteinrichtungAbschlussPersistenzTests`), geprüft über
  denselben **und** einen frischen `SwiftDataSpeicher`.
- Zweimaliger Import derselben Datei (Zusammenführen) → zweiter Lauf ergibt für alle Datensätze
  „unverändert", keine Duplikate, keine neuen Revisionen, `lokalerZaehler` unverändert.
- Wechselseitiger Import zweier unabhängig gewachsener Bestände konvergiert: nach dem zweiten,
  jeweils rückwärts gerichteten Import ändert ein dritter Durchlauf in keiner Richtung mehr etwas.
- Grabstein-Fälle (ADR-009 §4.8, alle drei Pflichtfälle): Grabstein gegen ältere Änderung,
  Grabstein gegen neuere Wiederherstellung, Grabstein gegen gleichrangige Wiederherstellung
  (Konflikt) – jeweils in beiden Vergleichsrichtungen.
- Papierkorb-Bereinigung: Ausgabe genau 30 Tage alt (Grenzfall) vs. 29 Tage (noch nicht fällig).
- Sicherung: Aufbewahrungsgrenzen an beiden Rändern (11. Stand verdrängt den ältesten
  nicht-angehefteten, 30-Tage-Grenze), angeheftete Sicherung übersteht beide Grenzen.
- Wiederherstellung (`vollstaendigWiederherstellen`) mit vorhandenen Papierkorbobjekten und
  Grabsteinen im **Zielbestand** – werden vollständig durch den Dateiinhalt ersetzt, kein Rest.
- Migrationssicherung: erster Start (noch keine Store-Datei) erzeugt keine Kopie und keinen
  Fehler; ein fehlgeschlagener Kopiervorgang (z. B. kein Speicherplatz) verhindert **nicht** das
  Öffnen des Containers (die Migrationssicherung ist ein Best-Effort-Sicherheitsnetz zusätzlich
  zur ADR-003-Fixture-Migrationsprüfung, keine Vorbedingung für den App-Start – sonst würde ein
  voller Datenträger die App vollständig unbenutzbar machen, das schwerere Problem).

## 6. Pflicht-Tests (Übersicht)

### Ebene 1 – `AusgabenDomainTests`

- `Zusammenfuehrung`: alle Fälle der ADR-009-§4.5-Tabelle, generisch für Stammdaten-Fassungen
  **und** `AusgabeFassung`; Konvergenz bei wechselseitigem Import.
- `AusgabeFassung`/Grabstein-Vergleich: alle drei ADR-009-§4.8-Pflichtfälle, beide Richtungen.
- `PapierkorbBereinigung`: Grenztag (30 vs. 29 Tage), mehrere fällige, keine fälligen, Idempotenz
  über zwei aufeinanderfolgende Läufe, robust gegen einen fehlschlagenden Einzeltreffer (übrige
  Treffer werden trotzdem bereinigt).
- `SicherungsVerwaltung` (dateibasiert, temporäres Testverzeichnis): Aufbewahrung an beiden
  Rändern, Anheften/Lösen, stabile Reihenfolge bei Gleichstand-Tag über `sequenz`.
- `SicherungsDatei`: Codable-Roundtrip über alle sechs Listen, Ablehnung unbekannter
  `formatVersion`.
- `ImportOrchestrierung`: Wirkungsübersicht-Zählung je Typ korrekt (inkl. Ausgaben-Grabsteine),
  Konfliktentscheidung → korrekter `ZusammenfuehrungsSchreibplan`, „beide behalten" erzeugt neue
  UUID mit sichtbarer Markierung je Typ, `vollstaendigWiederherstellen`-Wirkungsübersicht enthält
  keine Konfliktangabe; feste Ablaufreihenfolge belegt (Wirkungsübersicht ohne abgeschlossene
  Konfliktentscheidungen liefert noch keinen Schreibplan, ein Schreibplan ist erst nach
  erfolgreicher `ReferentielleValidierung` erreichbar).
- `ReferentielleValidierung`: vollständiger Bestand wird akzeptiert; je fehlender
  Kategorie-/Unterkategorie-/Händler-/Zahlungsquellen-Referenz einer Ausgabe wird
  `ImportFehler.haengendeReferenzen` mit korrekter Ausgabe-ID/Feld/fehlender-ID geworfen – sowohl
  für eine beschädigte/unvollständige Datei (Prüfrahmen: Dateiinhalt allein, Modus „vollständig
  wiederherstellen") als auch für einen konfliktbedingt unzulässigen Schreibplan (eine über eine
  Konfliktentscheidung – inklusive „beide behalten" – in den Schreibplan gelangte Ausgabe
  verweist auf eine im finalen Bestand fehlende Referenz, Modus „zusammenführen"); mehrere
  gleichzeitige Hänger werden vollständig aufgelistet, nicht nur der erste. Zusätzlich: Eine
  Ausgabe mit gesetzter `unterkategorieID`, deren `elternKategorieID` von der eigenen
  `kategorieID` abweicht, wirft `ImportFehler.unterkategorieGehoertNichtZurKategorie` – geprüft
  sowohl dateiintern (Modus „vollständig wiederherstellen") als auch für einen konfliktbedingt
  entstandenen Mismatch im finalen Schreibplan (Modus „zusammenführen", inklusive des Falls,
  dass Ausgabe und Unterkategorie aus unterschiedlichen, jeweils für sich gültigen
  Konfliktentscheidungen stammen); eine korrekt zugeordnete Unterkategorie wird nicht
  fälschlich abgelehnt. Zusätzlich: Eine Unterkategorie ohne referenzierende Ausgabe, deren
  `elternKategorieID` auf keine im finalen Bestand vorhandene Kategorie zeigt, wirft
  `ImportFehler.unterkategorieOhneKategorie` – geprüft sowohl dateiintern (Modus „vollständig
  wiederherstellen") als auch für den final aufgelösten Bestand (Modus „zusammenführen", inklusive
  einer Unterkategorie, die unverändert aus dem lokalen Bestand übernommen wird); eine von keiner
  Ausgabe referenzierte, aber korrekt zugeordnete Unterkategorie wird nicht fälschlich abgelehnt.

### Ebene 2 – `AusgabenPersistenzTests`

- `GrabsteinRepositoryPersistenzTests`, `endgueltigLoeschen`-Atomarität + Fehlerinjektion (Muster
  wie `AtomaritaetTests`/`TransaktionsFehlerinjektionTests`), Fehler bei nicht-Papierkorb-Ausgabe.
- `ImportSchreiberPersistenzTests`: vollständige Wiederherstellung (Roundtrip aller sechs Typen,
  `geraeteID` unverändert, `lokalerZaehler` korrekt angehoben, vorhandener Bestand vollständig
  ersetzt), Zusammenführen-Schreibplan (Upserts, Löschungen, Grabstein-Upserts, Zähler-Anhebung
  über gesehene statt nur gewonnene Revisionen), je ein Fehlerinjektionstest pro Modus (kein
  Teilzustand, geprüft über denselben **und** einen frischen `SwiftDataSpeicher`). Ergänzt: Ein
  von `ImportOrchestrierung` referentiell abgelehnter Schreibplan erreicht `ImportSchreiber`
  nie – ein Test belegt `SwiftDataSpeicher.anzahlSpeichernAufrufe` unverändert in diesem Fall
  (kein Schreibvorgang, keine Sicherung).
- `MigrationTests` erweitert um `SchemaV3` → `SchemaV4` gegen einen neuen, dauerhaft eingecheckten
  `SchemaV3`-Fixture-Store (ADR-003 §6 „jeder Fixture-Stand"), inklusive eines Grabstein-freien
  Ausgangszustands (Grabsteine existieren als Konzept erst ab `SchemaV4`, daher keine
  Grabstein-Zeile im Fixture nötig – die Migration prüft die reine Struktur-Erweiterung).
- `AusgabenModelContainerMigrationssicherungTests`: Kopie entsteht vor dem Öffnen bei
  vorhandener Store-Datei, kein Fehler beim allerersten Start ohne Store-Datei, wiederholte Starts
  überschreiben dieselbe Zieldatei statt zu akkumulieren, ein Kopierfehler blockiert den
  Container-Start nicht.

### Ebene 3 – `AusgabenUITests`

- Papierkorb: Ausgabe löschen → erscheint im Papierkorb → wiederherstellen → erscheint wieder in
  der regulären Liste.
- Sicherungen: „Jetzt sichern" erzeugt sichtbar einen neuen Stand in der Liste.
- Import: Wirkungsübersicht ist vor jeder Bestätigung sichtbar; bei „zusammenführen" mit
  mindestens einem Konflikt ist „Fortfahren" ohne Entscheidung für jeden Konflikt gesperrt (kein
  stiller Standard).
- Import: Abbruch nach Ansicht der Wirkungsübersicht bzw. während offener Konfliktentscheidungen
  hinterlässt keinen neuen Eintrag in der Sicherungen-Liste. Eine referentiell unvollständige
  Testdatei zeigt vor jeder Bestätigung eine deutsche Fehlermeldung und erzeugt ebenfalls keinen
  neuen Sicherungsstand.

## 7. Bekannte, bewusst offene Restpunkte (nicht Blocker für P6)

- Externer Zielordner-Export + 14-Tage-Erinnerung: siehe „Nicht-Scope" – wird nach diesem Paket in
  `docs/architecture/projektstruktur.md` als bekannte Lücke nachgetragen.
- Referentielle Validierung (Invariante 11) lehnt bei einem Hänger den **gesamten** Import ab,
  statt einzelne betroffene Datensätze zu überspringen oder eine Teilmenge zu importieren –
  bewusst konsistent mit ADR-007 §4.2 („kein Teilimport, kein Versuch, so viel wie möglich zu
  übernehmen"). Eine feinere, satzweise Behandlung hängender Referenzen ist keine P6-Anforderung
  und bleibt zurückgestellt.
