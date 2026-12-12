# P9.1-Akzeptanzmatrix: iPhone-Feedback, Händler und Schnellerfassung

- Version: 1.2 (Freigabefassung. Gegenüber Version 1.1 ausschließlich konsolidierend: die vier
  zuletzt offenen Benutzerentscheidungen D-E bis D-H sind verbindlich getroffen und in Abschnitt 15
  überführt; Abschnitt 16 „Verbleibende offene Benutzerentscheidungen“ entfällt, es verbleibt keine
  offene Entscheidung. Keine fachliche Änderung gegenüber 1.1.

  Version 1.1 war die Überarbeitung nach Gegenprüfung `REVISION_REQUIRED` der Version 1.0:
  Signing-Konfiguration über eine lokale, nicht eingecheckte `.xcconfig` statt eines Commits der
  persönlichen Team-ID (E-16, D-A entfällt); D-C entschieden – die aktuelle Testinstallation wird
  einmalig gelöscht, kein „Bar“-Backfill; **neue verbindliche Update- und Migrationsinvariante
  I-15** samt Testreihe und Geräteprüfung; Standard-Zahlungsquelle widerspruchsfrei konsolidiert
  (E-10); Lokalisierungsverfahren ohne Formatierungs-Commit und mit präzise abgegrenztem Prüfschritt
  (E-17, D-B entfällt); Logo-Wiederherstellung als vollständige Zustandsmatrix mit
  Reparaturzusicherung (E-9); K14-Stopp-Punkt unmittelbar nach der Händlerauswertung (Stopp D).)
- Status: **FREIGEGEBEN.** Unabhängige Gegenprüfung der Version 1.1: `APPROVED`. Alle
  Benutzerentscheidungen sind getroffen (Abschnitt 15); es verbleibt keine offene Entscheidung.
  Die Implementierung beginnt mit Schritt 0 (Abschnitt 12) in einer eigenen Sitzung.
- Basis-Commit: `d16a85c` („P9-Review: finale Opus-Nachprüfung dokumentiert“, P9 abgeschlossen)
- Bezug: F-01, F-02, F-04, F-05, F-08, F-09, F-10, F-17, F-19, F-20, F-21, F-22, UC-01, UC-02, UC-07,
  UC-08, UC-09, UC-10, UC-11; `docs/02_spezifikations_review_und_praezisierungen.md` K5, K10, K11,
  K12, K14; ADR-003 (Persistenz/Migration), ADR-004 (CloudKit-Auflagen), ADR-006 (Geld/Zeit),
  ADR-007 (Sicherung/Wiederherstellung), ADR-008 (Datenschutz), ADR-009 (Konfliktstrategie),
  ADR-010 (Modulstruktur); `docs/architecture/persistenz-schema.md`,
  `docs/architecture/repository-vertraege.md`; P4-, P5-, P9-Verträge (`docs/reviews/`).
- Anlass: Rückmeldungen aus der ersten Installation auf dem persönlichen iPhone.

---

## 0. Git-Ausgangslage und Umgang mit fremden Arbeitsbaumänderungen

Stand zu Planungsbeginn, ermittelt über `git status --porcelain`, `git diff` und einen
JSON-semantischen Vergleich gegen `HEAD`:

```
 M Ausgaben.xcodeproj/project.pbxproj
 M Ausgaben/Localizable.xcstrings
```

Branch `main`, 47 Commits vor `origin/main`, kein Stash. Zusätzlich existiert der Worktree
`.claude/worktrees/p9-fix-bundle` auf Branch `p9-nachbesserung-bundle` (identischer Commit `d16a85c`).

**Beide Änderungen stammen aus der Installation auf dem persönlichen iPhone (Xcode), nicht aus einem
Arbeitspaket. Sie werden als fremde, zu schützende Änderungen behandelt: In P9.1 wird keine
vorhandene Arbeitsbaumänderung überschrieben, bereinigt, zurückgesetzt oder beiläufig mitcommittet.**

### 0.1 `Ausgaben.xcodeproj/project.pbxproj` – 2 Zeilen, vollständig geprüft

```
+				DEVELOPMENT_TEAM = <LOKALE_TEAM_ID>;   (Debug,   App-Ziel, Zeile 410)
+				DEVELOPMENT_TEAM = <LOKALE_TEAM_ID>;   (Release, App-Ziel, Zeile 443)
```

Der gesamte Diff besteht aus genau diesen zwei Zeilen. Es ist eine persönliche Signierungs-Einstellung.

**Benutzerentscheidung: `DEVELOPMENT_TEAM` wird nicht eingecheckt.** Die Umsetzung erfolgt über eine
lokale, durch `.gitignore` ausgeschlossene `.xcconfig` (E-16) in einem eigenen, klar abgegrenzten
Konfigurationsschritt (Schritt 0 der Reihenfolge in Abschnitt 12).

**Bis dahin bleiben beide Zeilen als fremde Arbeitsbaumänderung unangetastet und werden nicht
committet.** In P9.1 werden bei jedem `git add` ausschließlich explizit benannte Pfade angegeben,
nie `git add -A`/`git add .`; vor jedem Commit, der `project.pbxproj` berührt, wird
`git diff --staged -- Ausgaben.xcodeproj/project.pbxproj` einzeln geprüft.

### 0.2 Eng begrenzter Check auf weitere persönliche oder gerätespezifische Projektwerte

Vollständige Suche über `project.pbxproj` nach `DEVELOPMENT_TEAM`, `CODE_SIGN_IDENTITY`,
`PROVISIONING_PROFILE`, `ORGANIZATIONNAME`, absoluten `/Users/`-Pfaden, Personennamen und
Deployment-Zielen. Ergebnis – **keine allgemeine Umstrukturierung, nur Befund und Einordnung**:

| Wert | Vorkommen | Einordnung | Maßnahme in P9.1 |
|---|---|---|---|
| `DEVELOPMENT_TEAM = <LOKALE_TEAM_ID>` | 2× (nur App-Ziel, Debug + Release) | **persönlich** | In lokale `.xcconfig` auslagern (E-16, Schritt 0) |
| `PRODUCT_BUNDLE_IDENTIFIER = com.marlow.ausgaben` (+ `.AusgabenTests`, `.AusgabenUITests`) | 6×, bereits in `HEAD` | Produktidentität, **nicht** Signing-Geheimnis. Enthält einen Namensbestandteil, ist aber der Schlüssel des App-Containers. | **Unverändert lassen.** Eine Änderung erzeugt einen neuen App-Container und damit vollständigen Datenverlust – sie verstieße direkt gegen I-15 (Abschnitt 5) |
| `IPHONEOS_DEPLOYMENT_TARGET` | Projektebene 26.5, App-Ziel 26.0, Testziele 26.5; alle bereits in `HEAD` | Inkonsistent; die 26.5 stammen erkennbar vom lokal installierten SDK zur Projektanlage. Nicht persönlich, aber umgebungsabhängig. | **Beobachtet, nicht geändert.** Wirksam ist für die App das Ziel-Level 26.0; eine Vereinheitlichung wäre eine Projektänderung ohne P9.1-Bezug und bleibt Folgearbeit |
| `LastUpgradeCheck = 2660` | 1×, bereits in `HEAD` | Xcode-Versionsmarker, harmlos | keine |
| `CODE_SIGN_IDENTITY`, `PROVISIONING_PROFILE*`, `ORGANIZATIONNAME`, absolute `/Users/`-Pfade | **0 Treffer** | – | keine |
| `xcuserdata/` (Schemata, Fensterzustände) | vorhanden, bereits durch `.gitignore` ausgeschlossen | korrekt | keine |

**Nebenbefund, bewusst nicht in P9.1 behoben:** Es ist kein `*.xcscheme` eingecheckt – alle Schemata
liegen im ignorierten `xcuserdata/`. Für einen reproduzierbaren `xcodebuild`-Aufruf wäre ein geteiltes
Schema nötig. Die Prüfkette (`scripts/pruefen.sh`) benutzt ausschließlich SwiftPM und ist davon nicht
betroffen; der Punkt wird als Folgearbeit vermerkt.

### 0.3 `Ausgaben/Localizable.xcstrings` – 3.980 geänderte Zeilen, semantischer Diff ist winzig

Der Zeilendiff ist irreführend groß. Der maschinelle JSON-Vergleich (beide Fassungen geparst, Schlüssel
und Werte verglichen) ergibt:

| Befund | Anzahl | Bewertung |
|---|---|---|
| In `HEAD` vorhanden, im Arbeitsbaum entfernt | **0** | Kein Übersetzungsverlust |
| Bestehende Schlüssel mit geändertem Wert | **0** | Keine stille Textänderung |
| Neu von Xcode extrahierte Schlüssel | **8** | siehe unten |
| Rest der 3.980 Zeilen | – | reine Formatierung und Reihenfolge |

Die Formatierungsdifferenz ist exakt bestimmt und damit maschinell umkehrbar:

- **Eingecheckte Form:** `json.dumps(obj, ensure_ascii=False, indent=2, sort_keys=True) + "\n"`.
  Dies wurde gegen `HEAD` verifiziert – der Rundlauf ist **byte-identisch**.
- **Xcode-Form:** `"key" : value` (Leerzeichen vor dem Doppelpunkt) und eine lokalisierte
  Sortierung, die `%`-Schlüssel nach vorn zieht.

Die 8 neu extrahierten Schlüssel:

| Schlüssel | Zustand | Herkunft |
|---|---|---|
| `ausgabenliste.filter.zeitraum.titel` | leer (`{}`) | `AusgabenListeFilterleiste.swift:127,132` – **echter Defekt, siehe D-1** |
| `Kategorie`, `Unterkategorie`, `Summe`, `Monat`, `Tag` | leer (`{}`) | Swift-Charts-`.value(_:)`-Labels, `AuswertungenAnsicht.swift:219–306` – siehe D-3 |
| `%lld / %lld / %lld / %lld` | `state: new` | `ImportAnsicht.swift:239` |
| `%lld → %lld` | `state: new` | `ImportAnsicht.swift:252` |

**Vorgehen in P9.1:** Die Datei wird weder pauschal übernommen noch pauschal zurückgesetzt, und es
gibt **keinen** Commit mit dem vollständigen Xcode-Formatierungsdiff. Das kontrollierte Verfahren
steht in E-17.

---

## 1. Trennung: bestehende Defekte gegenüber neuen Produktentscheidungen

Alles unter „Defekte“ ist eine bereits heute unerfüllte Zusicherung – diese Punkte sind auch ohne die
neuen Funktionen zu beheben. Alles unter „Produktentscheidungen“ ist neuer Umfang.

### 1.1 Bestehende Defekte (D)

| ID | Befund | Nachweis | Schwere |
|---|---|---|---|
| **D-1** | `ausgabenliste.filter.zeitraum.titel` fehlt in der committeten `Localizable.xcstrings` vollständig. SwiftUI fällt auf den Schlüssel selbst zurück – der Entwicklungsschlüssel steht sichtbar in der Ausgabenliste. | JSON-Prüfung gegen `HEAD`; `AusgabenListeFilterleiste.swift:127,132` | **hoch** |
| **D-2** | Zeitraum wird mehrfach untereinander angezeigt: in der Ausgabenliste als `LabeledContent` **und** als `Picker` mit demselben Titel (`:127` + `:132`); in den Auswertungen dreifach (`Section`-Header `:166`, `LabeledContent` `:167`, `Picker` `:172`). | Quelltext | mittel (UX) |
| **D-3** | Swift-Charts-Labels `.value("Summe"/"Kategorie"/"Unterkategorie"/"Monat"/"Tag", …)` sind `LocalizedStringKey` ohne Eintrag. Der Fallback ist zufällig korrektes Deutsch, der Schlüssel bleibt aber untranslated und würde bei einer zweiten Sprache brechen. | `AuswertungenAnsicht.swift:219,249,253,287,288,305,306` | niedrig |
| **D-4** | `%lld / %lld / %lld / %lld` und `%lld → %lld` stehen auf `state: new`. Xcodes positionale Vorschlagswerte sind semantisch identisch; kein sichtbarer Fehler. | `ImportAnsicht.swift:239,252` | niedrig |
| **D-5** | Das Betragsfeld der Erfassung wird **nie** fokussiert: `betragFokussiert` wird ausschließlich auf `false` gesetzt (`ErfassungAnsicht.swift:72,183`), nie auf `true`. Kapitel 4 verlangt wörtlich „Der Betrag ist fokussiert“. | Quelltext | **hoch** |
| **D-6** | **Es gibt keinen benutzerausgelösten Weg in den Papierkorb.** Der einzige Aufruf von `Ausgabe.geloescht(am:)` in der gesamten App liegt im 6-Sekunden-Rückgängig-Banner (`ErfassungAnsicht.swift:200`). Weder die Ausgabenliste noch das Bearbeiten-Formular bieten eine Löschaktion. F-10/UC-08 ist ohne Zeitdruck nicht erfüllbar. | `grep -rn "geloescht(am:" Ausgaben/` liefert genau einen Treffer | **hoch** |
| **D-7** | Im Detailformular scrollt das fokussierte Feld nicht zuverlässig über die Tastatur; Händler-/Notizfeld verschwindet. Am Gerät gemeldet, im Quelltext noch nicht lokalisiert. | Gerätemeldung | mittel |

D-1 bis D-6 sind belegt. D-7 ist eine Gerätemeldung ohne Quelltext-Ursache; die Ursachenermittlung
erfolgt am echten iPhone (Schritt 2, G-5), nicht am Simulator.

### 1.2 Neue Produktentscheidungen

Händlerverwaltung, Händlersymbole/-logos, Händler-Schnellzugriffe, Standard-Zahlungsquelle mit „Bar“,
Wegfall der Ersteinrichtung, Händlerauswertung, Händlername in der Übersicht, lokale
Signing-Konfiguration (E-16), dauerhafte Update-Fähigkeit (I-15).

---

## 2. Scope und Nicht-Scope

### 2.1 Scope

| ID | Umfang |
|---|---|
| **S-0** | Lokale Signing-Konfiguration: persönliche Werte aus `project.pbxproj` heraus in eine ignorierte `.xcconfig`, eingecheckte Vorlage, Prüfschritt gegen Rückfall (E-16). |
| **S-1** | Bereich „Händler“ unter „Verwaltung“: anlegen, bearbeiten, archivieren, entarchivieren. Optionale Standardkategorie; nur ein Händler mit gesetzter, nicht archivierter Standardkategorie ist als Schnellzugriff verwendbar. |
| **S-2** | Händler-Symbol (erweiterte kuratierte SF-Symbol-Liste) **oder** eigenes Logo aus der Fotomediathek via `PhotosPicker`, mit quadratischem Zuschnitt (verschieben/zoomen), Vorschau, Übernehmen/Abbrechen. |
| **S-3** | Händler-Schnellzugriffe in der Erfassung, deterministisch, sichtbar mit Name, Symbol/Logo und Standardkategorie. |
| **S-4** | Standard-Zahlungsquelle: „Bar“ bei Neuinstallation, höchstens eine aktive Standardmarkierung, Vorbelegung in Schnellerfassung und Detailformular. |
| **S-5** | Wegfall des Ersteinrichtungs-Bildschirms; atomare, automatische Erstanlage von Standardkategorien und „Bar“. |
| **S-6** | Erfassungs-UX: Fokus/Tastatur (D-5, D-7), „In den Papierkorb“ im Bearbeiten-Formular (D-6). |
| **S-7** | Zeitraumdarstellung: D-1 beheben, D-2 entdoppeln, Ausgaben und Auswertungen konsistent. |
| **S-8** | Übersicht: „Jüngste Ausgaben“ zeigt primär den Händlernamen; Kategorie sekundär bzw. als Fallback. |
| **S-9** | Auswertungen nach Händler: Umschaltung „Kategorien \| Händler“, Top-N + „Weitere“, Posten „Ohne Händler“, gemeinsamer Filterkontext (UC-09). |
| **S-10** | **Dauerhafte Update-Fähigkeit** ab der frischen P9.1-Installation (I-15): jeder nachfolgende Gerätebuild ist ein verlustfreies Update über die vorhandene App. |

### 2.2 Nicht-Scope (verbindlich)

- P10/P11, Face ID/Touch ID, Hintergrundschutz (F-23).
- CloudKit (P13). Es wird ausschließlich **CloudKit-Tauglichkeit** nach ADR-004 §4 gewahrt.
- App-Icon, Farbsystem, visuelle Hierarchie, allgemeines Redesign. **Ausdrücklich nach P9.1.**
- Automatische Logo-Suche, jede Netzwerkabfrage, jedes automatische Herunterladen.
- Rückwirkende Änderung bestehender Ausgaben aufgrund geänderter Händler-Standardkategorien.
- Händlerzusammenführung (K12: ausdrücklich Nicht-MVP).
- Budgets, neue Exportformate (CSV), fachfremde Diagramme.
- Wiederkehrende Ausgaben in Export/Import (offene P7-Folgearbeit).
- Externer Zielordner-Export mit 14-Tage-Erinnerung (ADR-007 §4.5, offene P6-Folgearbeit).
- **Allgemeine Umstrukturierung des Xcode-Projekts.** S-0 ändert ausschließlich die in E-16
  aufgezählten Stellen. Deployment-Ziel-Vereinheitlichung und geteilte Schemata bleiben Folgearbeit.
- **Sondermigration für die aktuellen P9-Testdaten** – entfällt durch die Benutzerentscheidung in E-18.
- Alle in `docs/reviews/p9-review.md` zurückgestellten Punkte (N-3 bis N-10, I-2-Optimierung).

---

## 3. Entscheidungen dieses Entwurfs (zur Opus-Prüfung)

### E-1 – Die Händler-Standardkategorie ist ein optionales Feld an `Haendler`, keine eigene Entität

`Haendler` erhält `standardKategorieID: UUID?`. Optional, weil (a) jeder Bestandshändler nach der
Migration ohne Wert existiert, (b) ADR-004 §4 für CloudKit optionale Attribute bzw. Vorgabewerte
verlangt, (c) ein Händler ohne Standardkategorie fachlich gültig bleibt (er ist dann nur kein
Schnellzugriff, S-1).

**Vorbelegung, keine Bindung.** Die Standardkategorie wird ausschließlich beim Setzen eines
Händler-Schnellzugriffs bzw. beim Auswählen eines Händlers im Detailformular als Vorschlagswert in
den Formularzustand geschrieben. `Ausgabe.kategorieID` bleibt frei wählbar. Eine Änderung der
Standardkategorie schreibt **niemals** eine bestehende `Ausgabe` um – strukturell gesichert dadurch,
dass kein Codepfad in `HaendlerRepository`/`SwiftDataSpeicher` beim Speichern eines Händlers
`SDAusgabe`-Zeilen anfasst (T-14).

**Referentielle Integrität** in der Repository-Schicht, nicht in der Datenbank (ADR-004 §4):
`HaendlerRepository.speichern(...)` lehnt eine `standardKategorieID` ab, die auf keine existierende
Kategorie zeigt. Eine als Standardkategorie referenzierte Kategorie ist nicht löschbar
(`StammdatenLoeschFehler.nochReferenziert`), konsistent mit der bestehenden Regel „nur löschbar,
solange kein einziger Verweis existiert“ (Doc 02). Archivieren bleibt erlaubt und macht den Händler
lediglich schnellzugriffs-untauglich.

### E-2 – Ein während der Erfassung neu angelegter Händler übernimmt die dort gewählte Kategorie

`ErfassungDetailAnsicht.speichern()` konstruiert den neuen `Haendler` bereits heute als Wert und
übergibt ihn an `AusgabeErfassung.speichern(_:neuerHaendler:heute:)` (eine Transaktion, P5-B-4).
P9.1 setzt beim Konstruieren zusätzlich `standardKategorieID = kategorieID` des Formulars. Kein
neuer Schreibpfad, keine zweite Transaktion. K12 bleibt unberührt.

### E-3 – Logo-Bytes liegen als Datei im Dateisystem, `Haendler` trägt nur einen Deskriptor

| Variante | Migration | Backup | Performance | Spätere Synchronisation |
|---|---|---|---|---|
| (a) `Data` im `@Model` | additiv, aber Blob in jeder Zeile | automatisch im JSON | **schlecht**: `HaendlerRepository.alle(...)` lädt bei 300 Händlern alle Blobs; Filterleiste, Auswertung und Export rufen das auf | CloudKit fasst große `Data` als `CKAsset`; jede Fassungsänderung überträgt das Bild |
| (b) **App-lokale Datei, stabile Referenz im Modell** | additiv, vier optionale Felder | erfordert bewusste Erweiterung des Formats | **gut**: Zeilen bleiben klein, Bytes werden nur bei tatsächlicher Darstellung geladen | Datei liegt außerhalb des CloudKit-Records – Bildsynchronisation ist in P13 eigens zu entscheiden |
| (c) separater Asset-Speicher als eigene `@Model`-Tabelle | zusätzliche Tabelle | wie (a) | mittel | wie (a) |

**Entscheidung: (b).** Begründung:

1. **K14 ist bereits knapp.** Das Auswertungsaggregat liegt laut `persistenz-schema.md` bei Median
   236–243 ms gegen einen 250-ms-Zielwert. P9.1 fügt der Auswertung einen Händler-Fetch hinzu (S-9).
   (b) hält den heißen Pfad frei von Bilddaten.
2. **Konsistenz mit ADR-007 §4.3.** Das Projekt legt nicht-relationale Nutzlast bereits bewusst ins
   Dateisystem (`Sicherungen/`, `Migrationssicherung/`).
3. **ADR-008 §4.3** verlangt Dateischutzklasse `.complete`; bei (b) explizit steuerbar.

**Konkrete Form.** Ablageort `Application Support/Haendlerlogos/`, Dateiname `<haendlerUUID>.jpg`.

```swift
public struct HaendlerLogo: Equatable, Hashable, Sendable, Codable {
    public let format: String        // fest "jpeg"
    public let kantenlaenge: Int     // fest 512
    public let byteGroesse: Int
    public let pruefsumme: String    // SHA-256 hex: Integritäts-, Reparatur- und Merge-Nachweis
}
public let logo: HaendlerLogo?
public let symbol: String?
```

Der Dateiname wird aus `metadaten.id` abgeleitet und **nicht** gespeichert – ein gespeicherter Pfad
liefe nach einer App-Neuinstallation (neuer Container-Pfad) ins Leere.

**Ausschluss.** `logo != nil` und `symbol != nil` dürfen nie gleichzeitig gelten (I-4).

### E-4 – Händlerlogos werden im JSON-Backup mitgesichert, in einer eigenen Top-Level-Liste

„Keine still verlorenen Logos“ ist Auftragsvorgabe, und ADR-007 §4.1 verlangt: „Ein Import in eine
leere Installation muss den Zustand exakt rekonstruieren.“

```swift
public let haendlerLogos: [HaendlerLogoFassung]   // { haendlerID, format, kantenlaenge, pruefsumme, datenBase64 }
public static let aktuelleFormatVersion = 2
```

Getrennte Liste statt eines Felds in `Haendler`, weil `HaendlerRepository.alle(...)` von Filterleiste,
Auswertungen und Export aufgerufen wird – lägen die Bytes in `Haendler`, würde jeder dieser Aufrufe
alle Bilder materialisieren. Der Export holt die Bytes einmalig über `HaendlerLogoSpeicher`.

**Kompatibilität.** `SicherungsDatei.init(from:)` prüft `formatVersion` weiterhin als erstes Feld
(P6-Invariante 10) und liest `haendlerLogos` über `decodeIfPresent(...) ?? []`; `Haendler.init(from:)`
liest die neuen Felder über `decodeIfPresent`. Format-1-Dateien bleiben vollständig importierbar (T-22).

**Größenabschätzung.** 512×512 JPEG q0,8 ≈ 30–60 KB, Base64 ≈ 40–80 KB; bei 300 Händlern mit Logo
Obergrenze ~24 MB JSON. Tragbar, aber nicht beiläufig – daher die harte Grenze aus E-5 und der
sichtbare Exporthinweis.

### E-5 – Feste, dokumentierte Bildgrenzen

| Größe | Wert | Grund |
|---|---|---|
| Zielkantenlänge | **512 × 512 px** | Deckt @3x bis 170 pt ab und lässt das spätere Redesign offen, ohne Neuerfassung zu erzwingen |
| Format | **JPEG, Qualität 0,8** | Fotos, kein Alphakanal nötig; fest kodiert, damit `HaendlerLogo.format` nie mehrdeutig ist |
| Harte Obergrenze je Datei | **256 KB** | Bei Überschreitung einmalig Qualität 0,6; bleibt sie überschritten, Ablehnung mit deutscher Meldung |
| Gesamtbudget | **weich, 300 Logos ≈ 75 MB** | Dokumentiert, Teil der Exportwarnung |

**Das unbearbeitete Originalfoto wird nie gespeichert.** Der `PhotosPicker` liefert die Daten in den
Prozessspeicher, der Zuschnitt erzeugt daraus das 512er-JPEG, und ausschließlich dieses wird
geschrieben. Es gibt keinen Zwischenspeicher-Pfad für das Original.

### E-6 – `PhotosPicker` ohne Fotomediathek-Berechtigung

`PhotosUI.PhotosPicker` läuft außerhalb des App-Prozesses; die App benötigt **kein**
`NSPhotoLibraryUsageDescription` und keinen `PHPhotoLibrary`-Berechtigungsdialog. Ein direkter
`PHPhotoLibrary`-Zugriff wird ausdrücklich nicht implementiert.

Der Zuschnitt ist eine eigene SwiftUI-Ansicht (`HaendlerLogoZuschnittAnsicht`): quadratischer Rahmen,
`MagnifyGesture` + `DragGesture`, begrenzte Zoomfaktoren, Live-Vorschau in der späteren Anzeigegröße,
„Übernehmen“/„Abbrechen“. Es gibt keine Systemkomponente für quadratischen Zuschnitt hinter
`PhotosPicker`; die Eigenimplementierung ist unvermeidbar und bleibt bewusst klein. Die
Zuschnitt-Mathematik (Quellrechteck aus Zoom/Versatz) wird als **reine, testbare Funktion** von der
Gestenansicht getrennt (R-6).

### E-7 – Fallbackkette bei fehlendem, beschädigtem oder unlesbarem Logo

Fest definierte, an genau einer Stelle implementierte Reihenfolge (`HaendlerDarstellung`):

1. Logodatei existiert, ist lesbar und ihre SHA-256-Prüfsumme entspricht `HaendlerLogo.pruefsumme`
   → Logo anzeigen.
2. Andernfalls, wenn `symbol != nil` → Systemsymbol anzeigen.
3. Andernfalls → festes Ersatzsymbol `storefront`.

**In keinem Fall wird der Datensatz automatisch verändert.** Insbesondere wird ein `logo`-Deskriptor
ohne passende Datei **nicht** stillschweigend auf `nil` gesetzt: Genau dieser Deskriptor ist der
Anker, an dem ein erneuter Import die Datei wiederherstellen kann (E-9). Die Händlerverwaltung zeigt
an der betroffenen Zeile „Logo nicht lesbar“ mit den Aktionen „Neu wählen“ und „Entfernen“.

### E-8 – Merge-Import: der Logo-Deskriptor nimmt am Fassungsvergleich teil, die Bytes folgen ihm

`Haendler` fließt bereits generisch durch `Zusammenfuehrung`, `ZusammenfuehrungsSchreibplan` und
`ImportWirkungsUebersicht` (`TypUebersicht<Haendler>`); die neuen Felder – inklusive
`HaendlerLogo.pruefsumme` – reisen ohne Änderung an der Merge-Logik mit. Gewinnt eine eingehende
Fassung, wird ihr Deskriptor übernommen und die zugehörige Datei aus `haendlerLogos` geschrieben.
Gewinnt die lokale Fassung, bleibt die lokale Datei unangetastet und die eingehenden Bytes werden
verworfen.

**Bekannte Lücke, ausdrücklich dokumentiert:** Zwei Fassungen mit identischer Änderungskennung, aber
unterschiedlicher `pruefsumme`, sind nach ADR-009 §4.4 ein regulärer, vorzulegender Konflikt – die
Wirkungsübersicht zeigt jedoch nur „Händler X“, nicht „unterschiedliche Logos“. Eine Bildvorschau im
Konfliktdialog ist **Nicht-Scope** und wird als Folgearbeit vermerkt.

### E-9 – Zustandsmatrix der Logo-Wiederherstellung (überarbeitet)

Logodateien liegen außerhalb der Datenbank und können nicht Teil derselben SwiftData-Transaktion
sein. ADR-007 §4.6 fordert „genau einen Speichervorgang“ ausdrücklich für den **Datenbestand**.

**Vier-Phasen-Ablauf, für beide Importmodi identisch:**

| Phase | Tätigkeit |
|---|---|
| **P1 – Bereitstellen** | Alle eingehenden Logo-Bytes werden nach `Haendlerlogos.eingehend/<uuid>.jpg` geschrieben und **jede** Datei gegen ihre `pruefsumme` verifiziert. Fehlschläge werden gesammelt, brechen aber nicht ab. Der Live-Ordner bleibt unberührt. |
| **P2 – Datenbank** | Genau ein `sichernMitRollback()` wie bisher. Unverändert atomar. |
| **P3 – Übernehmen** | Nur bei erfolgreichem P2. Modus „zusammenführen“: jede bereitgestellte Datei wird einzeln atomar nach `Haendlerlogos/` ersetzt. Modus „vollständig wiederherstellen“: `Haendlerlogos/` wird zuerst nach `Haendlerlogos.vorherig/` **verschoben** (nicht gelöscht), dann werden die bereitgestellten Dateien hineingelegt. |
| **P4 – Abgleich und Bericht** | Für **jeden** `SDHaendler` mit Logo-Deskriptor: Datei vorhanden und Prüfsumme passend? Das Ergebnis ist der abschließende, sichtbare deutsche Bericht. Bei vollständigem Erfolg wird `.vorherig/` entfernt, sonst bleibt es erhalten und wird im Bericht benannt. |

**Zustand je Fall:**

| Fall | DB-Deskriptor | Alte Datei | Neue Datei | Sichtbarkeit |
|---|---|---|---|---|
| Vollständiger Erfolg | neu | ersetzt bzw. `.vorherig/` entfernt | vorhanden, Prüfsumme passt | Bericht „alle Logos wiederhergestellt“ |
| Einzelne Schreibfehler | neu (unverändert gültig) | bei „wiederherstellen“ in `.vorherig/` erhalten | fehlt für die betroffenen Händler | Betroffene namentlich im Bericht; Anzeige nach E-7; `.vorherig/` bleibt erhalten |
| Mehrere Schreibfehler | wie oben | wie oben | wie oben | Vollständige Liste, nicht nur der erste Fehler (T-24) |
| **Abbruch vor dem DB-Commit** | **unverändert** | unverändert | `.eingehend/` wird verworfen | Kein Bericht nötig; Bestand exakt wie vorher |
| **Abbruch nach dem DB-Commit** | neu | in `.vorherig/` erhalten | teilweise | Nächster App-Start führt P4 erneut aus und benennt die Lücke |
| **Erneuter Import derselben Sicherung** | identisch | – | wird neu geschrieben | **Repariert jeden Teilfehler**, siehe unten |
| Merge, Händler gewinnt, Logodatei schlägt fehl | neu (Gewinnerfassung) | unverändert | fehlt | Im Bericht benannt; E-7-Fallback; durch erneuten Import reparierbar |

**Reparaturzusicherung (verbindlich).** Der Deskriptor in der Datenbank ist die einzige Wahrheit; die
Datei ist eine gegen `pruefsumme` verifizierbare Beilage. Ein erneuter Import derselben Sicherung
durchläuft P1–P4 unverändert und schreibt jede Datei neu, deren Prüfsumme nicht passt oder die fehlt.
Damit gilt: **Ein Teilfehler ist niemals dauerhaft und niemals still** – er ist im Bericht benannt,
in der Verwaltung sichtbar („Logo nicht lesbar“) und durch Wiederholung desselben Imports vollständig
behebbar (T-24a). Ein undefinierter Mischzustand ist ausgeschlossen, weil ein Deskriptor ohne
passende Datei ein wohldefinierter, angezeigter Zustand ist – kein Zwischenzustand.

**Begründung für die Reihenfolge:** Die Umkehrung – ein fehlgeschlagener Bildschreibvorgang rollt die
Wiederherstellung des gesamten Finanzbestands zurück – wäre ein deutlich schlechterer Ausfall. Ein
Bild ist ersetzbar und reproduzierbar wiederherstellbar, der Datenbestand nicht.

**Verwaisten-Bereinigung** (Abschnitt 7) überspringt `.eingehend/` und `.vorherig/` und läuft nie
unmittelbar nach einem Import.

### E-10 – Standard-Zahlungsquelle (konsolidiert und widerspruchsfrei)

**Ablageort.** Geprüft:

| Ort | Bewertung |
|---|---|
| `Installationszustand.standardZahlungsquelleID` | **Verworfen.** Nicht `Codable`, liegt laut ADR-007 §4.7 außerhalb des exportierten Bestands. Die Einstellung ist Nutzerinhalt und ginge bei jeder Wiederherstellung still verloren. |
| Eigenes `@Model` „Einstellungen“ | **Verworfen.** Eine Tabelle für ein Bit; zusätzlicher Migrations-, Export- und Merge-Aufwand ohne Nutzen (CLAUDE.md §6). |
| **`Zahlungsquelle.istStandard: Bool = false`** | **Gewählt.** Reist ohne Änderung durch Export, Import, Merge und Migration; CloudKit-tauglich (Vorgabewert, kein `.unique`). |

**Verbindliches Verhalten – vollständig und widerspruchsfrei:**

1. **Frische P9.1-Installation:** Die automatische Ersteinrichtung (E-11) legt „Bar“ an und setzt
   `istStandard = true`. „Bar“ ist damit die Standardquelle.
2. **Weitere Quellen kommen hinzu:** „Bar“ **bleibt** Standard. Das Anlegen einer Zahlungsquelle
   setzt niemals selbst eine Standardmarkierung – `ZahlungsquelleRepository.speichern(...)` ändert
   das Flag anderer Zeilen grundsätzlich nicht.
3. **Ausdrückliche Wahl einer anderen Quelle:** ersetzt „Bar“ als Standard. Ausschließlich über den
   Vertrag `standardZahlungsquelleSetzen(id:heute:)`.
4. **Höchstens eine aktive Quelle** trägt die persistierte Markierung (I-5). Bewusst „höchstens“
   statt „genau“: Nach Migration einer fremden Bestandsinstallation, nach Archivieren der bisherigen
   Standardquelle und in einem Bestand ganz ohne Zahlungsquellen gibt es legitim keine. „Genau eine“
   würde dort eine willkürliche Auswahl erzwingen – der Auftrag verlangt „ohne zufällige Auswahl“.
5. **Alte Ausgaben werden durch einen Standardwechsel nie verändert** (I-1a): Die Standardquelle ist
   ausschließlich eine Vorbelegung für **neue** Erfassungen; `SDAusgabe.zahlungsquelleID` wird von
   keinem Standardwechsel-Pfad berührt (T-20a).

**Durchsetzung** in der Repository-Schicht, nicht in der Datenbank (ADR-004 §4):

```swift
func standardZahlungsquelleSetzen(id: UUID?, heute: Kalendertag) async throws
```

setzt in **einer** Transaktion das Flag der Zielzeile und löscht es bei allen anderen. Ein Wechsel ist
damit nie ein Zwei-Schritt-Vorgang, der zwei Standardquellen hinterlassen könnte. `id: nil` bedeutet
„keine Standardquelle“ und löscht alle Markierungen.

**Ableitung der wirksamen Standardquelle** (reine Domänenfunktion `StandardZahlungsquelle.ermitteln(_:)`,
deterministisch, ohne Persistenzbezug):

1. Genau eine aktive Quelle mit `istStandard == true` → diese.
2. Keine markierte, aber **genau eine** aktive Quelle insgesamt → diese (eindeutig, nicht geraten).
3. Sonst → keine. Schnellerfassung speichert dann ohne Zahlungsquelle (nach F-02 zulässig).
4. Mehrere markierte aktive Quellen (nur durch einen fremden Merge-Import erreichbar): kleinste
   `sortierung`, bei Gleichstand kleinster `metadaten.id.uuidString` – ein fester, reproduzierbarer
   Wert statt Zufallsreihenfolge, analog zu `Schnellkategorien`/`Auswertung`.

**Archivieren der Standardquelle** (`ZahlungsquelleDetailAnsicht`) verlangt **vor** dem Abschluss eine
nachvollziehbare Entscheidung:

- mehrere aktive Quellen verbleiben → Auswahlliste **ohne Vorauswahl**, Abschluss erst nach Wahl;
- genau eine aktive Quelle verbleibt → sie wird namentlich benannt und mit einer Bestätigung übernommen;
- keine verbleibt → Hinweis „danach existiert keine Standardquelle“, Abschluss auf Bestätigung.

Archivieren und Standard-Umsetzung laufen in **derselben** Transaktion, damit nie der Zustand
„archivierte Standardquelle“ entsteht (I-6, T-21).

**Import und Merge mit widersprüchlichen Markierungen – deterministisch und transaktional:**

- `istStandard` ist ein gewöhnliches Feld von `Zahlungsquelle` und nimmt am regulären
  Fassungsvergleich nach ADR-009 teil; es gibt keine Sonderbehandlung im Merge.
- Nach **beiden** Importmodi läuft im **selben** Schreibvorgang eine Normalisierung: Tragen nach dem
  Anwenden des Schreibplans mehrere aktive Quellen die Markierung, bleibt genau die nach Regel 4
  gewählte bestehen, alle übrigen werden gelöscht. Trägt eine **archivierte** Quelle die Markierung,
  wird sie gelöscht.
- Die Normalisierung ist Teil derselben Transaktion wie der Import; ein Fehlschlag rollt beides
  gemeinsam zurück (T-20b).
- Die Wirkungsübersicht weist eine dadurch verworfene Markierung aus, damit der Wechsel nicht still
  geschieht.

**Kein „Bar“-Backfill.** Weder die Migration noch die App-Initialisierung legt „Bar“ in einem bereits
befüllten Bestand an oder setzt dort eine Standardmarkierung (E-18, I-11). Für fremde
Bestandsinstallationen greift die Ableitungsregel 2/3; es entstehen **keine Duplikate**, weil der
Ersteinrichtungspfad durch die Idempotenzbedingung „kein Kategorienbestand“ gar nicht erst ausgeführt
wird (T-25).

### E-11 – Ersteinrichtung entfällt; `ErsteinrichtungAbschluss` bleibt und wird direkt aufgerufen

`EinrichtungAnsicht.swift` und `EinrichtungUITests.swift` entfallen vollständig, ebenso
`AusgabenApp.erfordertEinrichtung`. Der vorhandene, atomare und idempotente Vertrag
`ErsteinrichtungAbschluss.abschliessen(kategorien:zahlungsquellen:heute:)` (P4-Nachbesserung) wird
unverändert weiterverwendet – er prüft „kein Kategorienbestand“ und schreibt in **einem**
`sichernMitRollback()`. `StammdatenEinrichtung.abschliessen(...)` wird um die feste Zahlungsquelle
„Bar“ mit `istStandard = true` erweitert und in `AusgabenApp.initialisieren()` aufgerufen, bevor die
Wurzelansicht erscheint.

**Fehler- und Wiederholungsverhalten.** Schlägt die automatische Ersteinrichtung fehl, darf die App
**nicht** mit leerem Stammdatenbestand starten – die Erfassung wäre unbedienbar (F-04 braucht
Kategorien). Stattdessen erscheint der bestehende `ContentUnavailableView`-Fehlerzustand mit deutscher
Meldung und einer Schaltfläche „Erneut versuchen“, die `initialisieren()` wiederholt. Da der Vertrag
atomar und idempotent ist, ist beliebig häufiges Wiederholen unschädlich (T-19).

**Bestandsinstallationen bleiben unangetastet:** Die Idempotenzprüfung liefert `false`, es wird nichts
geschrieben – weder „Bar“ noch eine Standardmarkierung (I-11, T-25). Genau diese Eigenschaft macht
den Aufruf auch bei **jedem nachfolgenden App-Start und jedem Update** unschädlich und ist damit
Baustein von I-15.

**F-01 wird bewusst umformuliert**, nicht stillschweigend unterlaufen:

> F-01: Die App legt beim ersten Start die Standardkategorien und die Zahlungsquelle „Bar“ automatisch
> und atomar an. Ein Einrichtungsablauf entfällt; Händler und weitere Zahlungsquellen werden unter
> „Verwaltung“ gepflegt.

Anzupassen: `docs/01_…` (F-01, Kapitel 4, Roadmap P4), `docs/02_…`,
`docs/architecture/systemuebersicht.md`, `docs/architecture/projektstruktur.md`,
`docs/testing/README.md`.

### E-12 – Händler-Schnellzugriffe stehen in einer **eigenen Zeile**, sie konkurrieren nicht mit den Kategorien

| Variante | Bewertung |
|---|---|
| Gemeinsames Raster mit 8 geteilten Plätzen | **Verworfen.** F-04 sichert wörtlich „sechs bis acht Aktionen“ für Kategorien zu. Jede Teilung kann diese Zusicherung unterschreiten, sobald genug Händler existieren – ein Anforderungsbruch als Nebenwirkung. |
| **Zwei getrennte Abschnitte** | **Gewählt.** Kategorien behalten unverändert ihre bis zu 8 Plätze. Darunter ein eigener Abschnitt „Händler“ mit **bis zu 4** Plätzen. Es gibt keine Konkurrenz, also auch keine Konkurrenzregel, die falsch sein könnte. |

**Deterministische Auswahl** – neue reine Funktion `Schnellhaendler.auswahl(...)`, analog zu
`Schnellkategorien.auswahl(...)`:

- Kandidaten: nicht archivierte Händler mit gesetzter `standardKategorieID`, deren Kategorie existiert
  und **nicht** archiviert ist. Alle anderen sind nie Kandidat.
- Nutzungszählung über dieselbe bereits geladene Ausgabenmenge wie
  `AusgabenNutzungszaehler.zaehleKategorieNutzung(...)` – kein zusätzlicher Fetch.
- Reihenfolge: Nutzungsanzahl absteigend; bei Gleichstand `Haendler.normalisiert(anzeigename)`
  aufsteigend; bei erneutem Gleichstand `metadaten.id.uuidString` aufsteigend.
- Begrenzung: `maxAnzahl = 4` (Konstante `Schnellhaendler.standardMaxAnzahl`).
- Kein Anheften in P9.1.

**Verhalten bei Archivierung oder geänderter Standardkategorie:** Der Schnellzugriff verschwindet beim
nächsten Neuberechnungsdurchlauf (nach jeder Erfassung, jedem Rückgängig und bei `.task`). Bereits
gespeicherte Ausgaben bleiben unverändert.

**Ein Tap setzt Händler und Kategorie gemeinsam** und speichert mit dem eingegebenen Betrag, dem
heutigen Datum und der wirksamen Standard-Zahlungsquelle (E-10) – ein einziger
`AusgabeErfassung`-Aufruf, dieselbe `wirdGespeichert`-Sperre gegen Doppel-Taps wie bei den
Kategorie-Schnellaktionen (P5-B-3). Es gibt **keine** automatische Händlerwahl ohne Tap.

**Händler mit mehreren historischen Kategorien** verwenden ausschließlich die verwaltete
`standardKategorieID`. Es gibt bewusst keine „häufigste Kategorie dieses Händlers“-Heuristik: Sie wäre
bei jedem Aufruf neu und damit nicht vorhersagbar.

### E-13 – Auswertungen: Umschaltung „Kategorien | Händler“, Top-8 + „Weitere“, kein Drill-down

- **Umschaltung** über einen `.segmented`-`Picker` im Kopf des Verteilungsabschnitts. Beide Diagramme
  gleichzeitig wurde verworfen (Auftragsvorgabe; Kapitel 4: „Diagramme dienen der Erklärung“). Die
  Umschaltung ist reiner Anzeigezustand und verändert **nicht** den `AuswertungsFilterkontext` –
  UC-09 bleibt strukturell gewahrt, weil beide Ansichten aus derselben geladenen `[Ausgabe]`-Menge
  rechnen (I-13).
- **Top-8 + Sammelposten „Weitere“**, dazu die Liste derselben neun Zeilen. Die Summe über alle neun
  Zeilen ist per Konstruktion exakt `Auswertung.gesamtsummeCent(ausgaben)` (I-8, T-27).
- **„Ohne Händler“ ist ein regulärer Posten** (`haendlerID == nil`) und nimmt am Top-N teil wie jeder
  andere. Er wird nie ausgefiltert; fällt er nicht unter die Top-8, geht sein Betrag wie jeder andere
  in „Weitere“ ein und bleibt in der Summe erhalten.
- **Kein Händler-Drill-down.** Eine zweite Navigationsebene mit eigenem Rückweg hätte geringen Nutzen,
  weil die Ausgabenliste (F-20) bereits einen vollwertigen Händlerfilter mit Rückweg besitzt
  (CLAUDE.md §6).
- **Archivierte oder nicht auflösbare Händler:** Der Anteil bleibt bestehen und wird mit dem
  gespeicherten Anzeigenamen gezeigt; ist der Händler nicht mehr auflösbar, gilt „Unbekannter
  Händler“. Ein Anteil verschwindet in keinem Fall (I-8).
- **Sortierung/Tie-Break** wie bei `KategorieAnteil`: Summe absteigend, dann
  `haendlerID?.uuidString ?? ""` aufsteigend (`nil` sortiert vor jeder UUID – dieselbe Konvention wie
  `UnterkategorieAnteil`, P9-I-7).

### E-14 – Übersicht „Jüngste Ausgaben“: Händlername primär, Kategorie sekundär

`UebersichtAnsicht` lädt zusätzlich `repositories.haendler.alle(einschliesslichArchivierter: true)`.
Die Zeile zeigt: Titel = Händlername, falls `haendlerID != nil` und auflösbar, sonst Kategoriename
(Fallback); Untertitel = Kategoriename, sofern der Titel der Händlername ist; führendes Symbol nach
E-7, sonst Kategoriesymbol; rechts der Betrag, unverändert. Betrag, Zeitraum und Filtersemantik
bleiben unverändert (`.aktuellerMonat`, P9-Entscheidung 4).

### E-15 – Zeitraumzeile: eine Zeile je Ansicht, Detail als zugehörige Unterzeile

`AusgabenListeFilterleiste` und `AuswertungenAnsicht` erhalten dieselbe Struktur:

- **Eine** Zeile: `Picker` mit dem Titel „Zeitraum“ (in den Auswertungen ohne zusätzlichen
  `Section`-Header desselben Wortlauts).
- Bei `.gewaehlterMonat` und `.benutzerdefiniert` unmittelbar darunter eine kompakte, visuell
  zugehörige Unterzeile mit dem konkret gewählten Zeitraum (`.font(.caption)`, `.secondary`).
- Bei den fünf übrigen Zeitraumarten entfällt die Unterzeile, weil der Picker-Wert den Zeitraum
  bereits vollständig benennt.

Beide Ansichten verwenden denselben Aufbau und Wortlaut. Die Schlüsselnamen bleiben getrennt
(`ausgabenliste.filter.zeitraum.*` / `auswertungen.zeitraum.*`); alle `accessibilityIdentifier` der
Sheets, Picker und Anzeigen bleiben unverändert, damit die bestehenden P9-Tests ohne Anpassung grün
bleiben (T-30).

### E-16 – Lokale Signing-Konfiguration über eine ignorierte `.xcconfig` (neu)

**Geprüfter Ist-Zustand des Projekts** (`project.pbxproj` vollständig gelesen):

- Es existiert **kein** `baseConfigurationReference` und **keine** `.xcconfig`-Datei.
- `DEVELOPMENT_TEAM` steht ausschließlich in den beiden `XCBuildConfiguration`-Blöcken des App-Ziels
  (`01A94BFD` Debug, `01A94BFE` Release). Die beiden Testziele tragen es nicht.
- Einzelne Zeilen einer versionierten Datei lassen sich nicht per `.gitignore` ausschließen – der
  Wert muss also physisch aus `project.pbxproj` heraus.

**Gewählte Umsetzung:**

| Datei | Versioniert? | Inhalt |
|---|---|---|
| `Konfiguration/Signing.xcconfig` | **ja** | `CODE_SIGN_STYLE = Automatic` und die Zeile `#include? "Signing.local.xcconfig"` |
| `Konfiguration/Signing.local.xcconfig` | **nein** (`.gitignore`) | `DEVELOPMENT_TEAM = <LOKALE_TEAM_ID>` – die einzige Stelle mit persönlichen Werten |
| `Konfiguration/Signing.local.xcconfig.beispiel` | **ja** | Kommentierte Vorlage ohne persönliche Werte |

**`<LOKALE_TEAM_ID>` ist in diesem Dokument durchgehend ein Platzhalter.** Die tatsächliche
Apple-Team-ID wird in diesem Repository an keiner Stelle genannt – weder in `project.pbxproj` noch in
der Dokumentation. Sie steht ausschließlich in der lokalen, durch `.gitignore` ausgeschlossenen
`Konfiguration/Signing.local.xcconfig` und wird dort einmalig von Hand eingetragen. Der Prüfschritt
T-43 setzt das für `project.pbxproj` maschinell durch (I-16).

> **Nachtrag Dezember 2026 (nachträglich ergänzt, Aussage oben unverändert):** Die Aussage traf vom
> 05.09.2026 an nicht mehr vollständig zu. Das damals versionierte Testprotokoll
> `p9-1-schritt-8-nachtrag-logs/uitests-import-logo-gruen.log` enthielt die Team-ID in einer Zeile der
> Build-Ausgabe. Vor der Veröffentlichung des Repositorys wurde die Team-ID dort in der gesamten Historie
> durch `<TEAM_ID>` ersetzt; Ablauf, Umfang und geänderte Commit-IDs stehen in
> [historienbereinigung-team-id.md](historienbereinigung-team-id.md).

Tragende Eigenschaften, die diese Lösung erst funktionsfähig machen:

- **`#include?` mit Fragezeichen** ist der *optionale* Include: Fehlt die Datei, wird die Zeile
  wirkungslos übergangen. Ohne Fragezeichen wäre eine fehlende Datei ein Build-Fehler. Genau das
  erfüllt die Vorgabe „muss auch ohne lokale Datei funktionieren“.
- Der Pfad in `#include?` ist **relativ zur einschließenden `.xcconfig`**, nicht zum Projekt.
- `baseConfigurationReference` muss auf eine **existierende** Datei zeigen – deshalb ist die
  eingecheckte `Signing.xcconfig` die referenzierte Datei, und nur sie bindet die lokale ein.

**Genau vier Änderungen an `project.pbxproj`** (keine darüber hinaus):

1. Eine `PBXFileReference` für `Konfiguration/Signing.xcconfig`.
2. Ein Eintrag in einer `PBXGroup`, damit die Datei im Navigator erscheint.
3. `baseConfigurationReference = <ref>;` in **genau** den zwei App-Ziel-Blöcken `01A94BFD` und
   `01A94BFE`.
4. Entfernen der beiden `DEVELOPMENT_TEAM`-Zeilen.

**Auswirkungen, geprüft:**

- **Prüfkette:** `scripts/pruefen.sh` ruft ausschließlich `xcrun swift-format`, `swift build` und
  `swift test` auf dem SwiftPM-Paket auf und öffnet `Ausgaben.xcodeproj` überhaupt nicht. Sie ist von
  S-0 **vollständig unberührt** und läuft ohne die lokale Datei.
- **Simulator-Builds** benötigen kein `DEVELOPMENT_TEAM`; sie funktionieren ohne die lokale Datei.
- **Gerätebuilds** funktionieren nach einmaliger lokaler Einrichtung unverändert.
- **Bundle-ID bleibt unverändert** – Voraussetzung für I-15.

**Rückfallschutz.** Xcode schreibt `DEVELOPMENT_TEAM` in die `project.pbxproj` zurück, sobald das Team
im Reiter „Signing & Capabilities“ geändert wird. Deshalb erhält `scripts/pruefen.sh` einen neuen,
verpflichtenden Schritt: Enthält `Ausgaben.xcodeproj/project.pbxproj` das Wort `DEVELOPMENT_TEAM`,
bricht die Prüfkette mit einer deutschen Meldung ab (T-43). Ein versehentlicher Rückfall ist damit
nicht committebar.

**Zeitpunkt.** S-0 ist **Schritt 0** und läuft vor allen anderen Schritten, weil ab Schritt 6 neue
Quelldateien in dieselbe `project.pbxproj` eingetragen werden. Erst in diesem Schritt werden die beiden
fremden `DEVELOPMENT_TEAM`-Zeilen entfernt – bis dahin bleiben sie unangetastet (Abschnitt 0.1).

### E-17 – Kontrolliertes Verfahren für `Localizable.xcstrings` (überarbeitet)

**Kein Commit mit dem vollständigen Xcode-Formatierungsdiff.** Grundlage ist der in Abschnitt 0.3
verifizierte Befund: Die eingecheckte Form ist exakt
`json.dumps(obj, ensure_ascii=False, indent=2, sort_keys=True) + "\n"` und byte-identisch reproduzierbar.

**Neues, versioniertes Werkzeug `scripts/xcstrings_werkzeug.py`** mit zwei Unterbefehlen:

- `normalisieren` – liest die Datei, **behält jeden Schlüssel und jeden Wert unverändert** und
  schreibt sie in der kanonischen eingecheckten Form zurück. Verlustfrei; das Xcode-Rauschen
  verschwindet, die 8 neu extrahierten Schlüssel bleiben erhalten.
- `pruefen` – der Prüfschritt unten.

**Ablauf in Schritt 1** – ein einziger, klein lesbarer Commit:

1. `normalisieren` auf den **aktuellen Arbeitsbaumstand** anwenden (die fremde Änderung wird dabei
   nicht verworfen, sondern in die eingecheckte Schreibweise überführt – alle 8 neuen Schlüssel
   bleiben).
2. Die inhaltlichen Korrekturen eintragen: D-1 (`ausgabenliste.filter.zeitraum.titel` = „Zeitraum“),
   D-3 (fünf eigene Chart-Schlüssel, siehe unten), D-4 (beide `%lld`-Schlüssel auf `translated`).
3. Den semantischen JSON-Vergleich gegen `HEAD` ausführen und sein Ergebnis wörtlich in den
   Commit-Text aufnehmen.

Der resultierende Diff umfasst dadurch **nur die tatsächlich geänderten Schlüssel**, nicht die 3.980
Formatierungszeilen. Ein reiner Zeilendiff bleibt für diese Datei dauerhaft kein tauglicher
Prüfnachweis; maßgeblich ist immer der semantische Vergleich.

**Abgrenzung des Prüfschritts – was `pruefen` ablehnt und was ausdrücklich nicht.** Der Schritt darf
legitime technische oder automatisch extrahierte Formatzeichenfolgen **nicht** pauschal ablehnen. Die
Unterscheidung ist möglich, weil `sourceLanguage` `"de"` ist: Fehlt einem Schlüssel die Übersetzung,
zeigt SwiftUI den **Schlüssel selbst**. Sichtbar falsch ist das nur, wenn der Schlüssel kein deutscher
Text ist.

| Klasse | Erkennung | Verhalten |
|---|---|---|
| **Entwicklungsschlüssel** (sichtbar falsch) | Schlüssel passt auf `^[a-z][a-z0-9_]*(\.[a-z0-9_]+)+$`, z. B. `ausgabenliste.filter.zeitraum.titel` | **Fehler**, Prüfkette bricht ab, wenn keine deutsche `stringUnit` mit `state == "translated"` existiert |
| **Im Code verwendet, im Katalog gar nicht vorhanden** | Alle Zeichenkettenliterale in `Ausgaben/**/*.swift`, die auf dasselbe Muster passen, gegen die Schlüsselmenge des Katalogs geprüft | **Fehler.** Genau dieser Fall ist D-1 – die bisherige Prüfung hätte ihn nicht gefunden, weil der Schlüssel im Katalog fehlte, statt dort unübersetzt zu stehen |
| **Deutscher Quelltext als Schlüssel** | z. B. `Blau`, `Kategorie`, `Summe` – passt nicht auf das Entwicklungsschlüssel-Muster | **Kein Fehler.** Der Fallback ist der korrekte deutsche Text. Wird als Hinweis gelistet |
| **Formatzeichenfolgen** | enthält `%` (z. B. `%lld → %lld`) | **Kein Fehler**, niemals Abbruchgrund. Hinweis, falls `state != translated` |

D-3 wird dennoch behoben – nicht weil die Prüfung es erzwänge, sondern weil ein Chart-Label ein
Oberflächentext ist: Die fünf `.value(_:)`-Aufrufe erhalten eigene Schlüssel
(`auswertungen.chart.summe`, `.kategorie`, `.unterkategorie`, `.monat`, `.tag`) und fallen damit in
die erste Klasse.

### E-18 – Aktuelle iPhone-Installation: einmaliges Löschen, keine Sondermigration (neu, D-C entschieden)

**Benutzerentscheidung:** Die aktuell installierte P9-Testversion wird vor dem ersten
P9.1-Gerätebuild gelöscht. Ihre Testdaten müssen nicht erhalten bleiben.

Daraus folgt verbindlich:

- Es wird **keine** Sondermigration und **kein** „Bar“-Backfill nur für die derzeitigen Testdaten
  entwickelt (Nicht-Scope).
- Die frische P9.1-Installation startet mit leerem Container, durchläuft die automatische
  Ersteinrichtung (E-11) und hat „Bar“ als Standardquelle.
- Die **allgemeine** Migration fremder Bestandsinstallationen bleibt davon unberührt und muss
  weiterhin verlustfrei sein und keine Zahlungsquellen duplizieren (I-11, T-25). Das Löschen ist eine
  Erleichterung für die Erprobung, keine Vereinfachung des Migrationsvertrags.
- **Das Löschen ist eine einmalige Ausnahme und ausdrücklich keine Update-Strategie** – ab der
  frischen P9.1-Installation gilt I-15 (E-19).

### E-19 – Dauerhafte Update-Fähigkeit ab der frischen P9.1-Installation (neu)

**Verbindliche Invariante I-15** (Abschnitt 5). Ab der frischen P9.1-Installation muss jeder
nachfolgende Gerätebuild – geplant etwa wöchentlich – als **Update über die vorhandene App**
installierbar sein. Kategorien, Unterkategorien, Händler samt Standardkategorien und Logos, Ausgaben,
Papierkorb, Grabsteine, Zahlungsquellen samt Standardmarkierung und Wiederholungsdaten bleiben dabei
vollständig erhalten. Kein zukünftiger Build darf zur Neuinstallation oder zur manuellen Neuerfassung
zwingen.

**Warum das eine echte Zusicherung ist und nicht selbstverständlich.** Der App-Container überlebt ein
Update nur, wenn drei Bedingungen erfüllt bleiben:

| Bedingung | Stand | Absicherung in P9.1 |
|---|---|---|
| **Stabile Bundle-ID** | `com.marlow.ausgaben`, eingecheckt | Wird nicht verändert (Abschnitt 0.2). Eine Änderung erzeugt einen neuen Container und damit Totalverlust |
| **Kompatible Signierung** | dieselbe Team-ID, `CODE_SIGN_STYLE = Automatic` | E-16 verlagert den Wert, ändert ihn aber nicht. Ein **Wechsel der Team-ID** würde iOS zur Ablehnung des Updates bzw. zum Löschen zwingen – deshalb ist der Wert in der lokalen Datei fest und wird nicht variiert (R-9) |
| **Lauffähiger Migrationspfad auf jede neue Schemaversion** | `AusgabenMigrationPlan`, vier Stufen, P9.1 ergänzt die fünfte | T-18, T-18a, T-44, T-45 |

**Ausdrücklich dokumentiert (auch in `docs/testing/README.md` und
`docs/architecture/persistenz-schema.md`):**

> **Löschen der App löscht den lokalen App-Container** – Datenbank, Sicherungsstände **und**
> `Haendlerlogos/`. **Ein Update über Xcode („Run“ über die bestehende Installation) löscht ihn
> dagegen nicht.** Vor einem später doch notwendigen Löschen ist zwingend die JSON-Sicherung
> **einschließlich Logos** (Formatversion 2) zu erzeugen und ihre Wiederherstellbarkeit zu prüfen.
> Der Ablauf der kostenlosen 7-Tage-Signierung macht die App nur startunfähig; der Container bleibt
> erhalten und ein erneuter Build mit derselben Team-ID und Bundle-ID stellt die Nutzbarkeit ohne
> Datenverlust wieder her.

**Zusätzliche Absicherung, die bereits existiert:** `AusgabenModelContainer.erzeugeProduktiv(...)`
legt vor **jedem** Öffnen eine Byte-Kopie des Stores unter `Migrationssicherung/vor-oeffnen.store` an
(ADR-003 §4). Bei einer fehlgeschlagenen Migration ist das der Rückweg. Diese Datei liegt im
Container und überlebt ein Update, nicht aber ein Löschen der App.

**Idempotente App-Initialisierung ohne Duplikate.** Bei jedem Start – also auch bei jedem Update –
laufen `StammdatenEinrichtung.abschliessen(...)` (No-op bei vorhandenen Kategorien, E-11),
`PapierkorbBereinigung` und der Wiederholungs-Erzeugungslauf (idempotent seit P7). P9.1 fügt die
Verwaisten-Bereinigung der Logodateien hinzu, die ausschließlich Dateien ohne zugehörige
`SDHaendler`-Zeile entfernt und nie unmittelbar nach einem Import läuft (Abschnitt 7). Kein
Startpfad legt bei vorhandenem Bestand etwas neu an (T-45).

---

## 4. Datenmodell, Schema und Migration

### 4.1 Domänenänderungen (`AusgabenDomain`)

| Typ | Änderung |
|---|---|
| `Haendler` | `+ standardKategorieID: UUID?`, `+ symbol: String?`, `+ logo: HaendlerLogo?`; Initialisierer lehnt `symbol != nil && logo != nil` ab (`HaendlerFehler.symbolUndLogoGleichzeitig`); `Codable` liest die drei Felder über `decodeIfPresent` |
| `HaendlerLogo` | **neu**: `format`, `kantenlaenge`, `byteGroesse`, `pruefsumme` |
| `Zahlungsquelle` | `+ istStandard: Bool = false`; `Codable` über `decodeIfPresent(...) ?? false` |
| `StandardZahlungsquelle` | **neu**: reine Ermittlungs- und Normalisierungsfunktionen nach E-10 |
| `Schnellhaendler` | **neu**: reine Auswahlfunktion nach E-12 |
| `AusgabenNutzungszaehler` | `+ zaehleHaendlerNutzung(_:) -> [UUID: Int]` |
| `Auswertung` | `+ HaendlerAnteil`, `+ verteilungNachHaendler(_:)`, `+ topNMitRest(_:n:)` |
| `HaendlerRepository` | Validierung der `standardKategorieID` in `speichern`; `alle(...)` unverändert **ohne** Bilddaten |
| `ZahlungsquelleRepository` | `+ standardZahlungsquelleSetzen(id:heute:)` (atomar, inkl. Archivierungsfall) |
| `HaendlerLogoSpeicher` | **neu**: `lesen`, `schreiben`, `entfernen`, `alleVorhandenen`, `bereitstellen`/`uebernehmen`/`verwerfen` für E-9; `Foundation`/`FileManager`-basiert, ohne SwiftData-Bezug (Linie von `SicherungsVerwaltung`) |
| `SicherungsDatei` | `+ haendlerLogos: [HaendlerLogoFassung]`, `aktuelleFormatVersion` 1 → **2** |
| `ExportErzeugung` | `+ haendlerLogoSpeicher`-Parameter, füllt `haendlerLogos` |
| `ImportOrchestrierung` / `ImportSchreiber` | Vier-Phasen-Ablauf und Bericht nach E-9; Standardquellen-Normalisierung nach E-10 |
| `StammdatenEinrichtung` | legt „Bar“ mit `istStandard = true` an |

### 4.2 `SchemaV6` – erforderlich, rein additiv

```swift
// SDHaendler zusätzlich:
public var standardKategorieID: UUID?
public var symbol: String?
public var logoFormat: String?
public var logoKantenlaenge: Int?
public var logoByteGroesse: Int?
public var logoPruefsumme: String?

// SDZahlungsquelle zusätzlich:
public var istStandard: Bool = false
```

Flache Attribute statt eines eingebetteten Wertetyps – konsistent mit `Aenderungskennung` und
`SDWiederholungsRegelVersion`. `HaendlerMapping` kapselt die Umwandlung in `HaendlerLogo?` (alle vier
Logo-Felder gesetzt → Deskriptor; alle `nil` → `nil`; jede Mischform ist ein Lesefehler, T-13).

**Migration `SchemaV5` → `SchemaV6`: `.lightweight`.** Alle neuen Attribute sind optional bzw. tragen
einen Vorgabewert; es gibt keine Datenwert-Transformation. Dieselbe Begründung wie bei
`migrationV3ZuV4`/`migrationV4ZuV5`. Insbesondere wird **keine** Standardquelle und **keine**
Standardkategorie rückwirkend gesetzt – das wäre eine Wertänderung an Bestandsdaten (I-11).

**CloudKit-Tauglichkeit (ADR-004 §4) bleibt gewahrt:** kein `@Attribute(.unique)`, jedes Attribut
optional oder mit Vorgabewert, keine `@Relationship`, keine `.deny`-Löschregel.

**Neuer Fixture-Store.** ADR-003 §6 verlangt, dass **jeder** eingecheckte Stand migriert und anhand
von Datenwerten geprüft wird. P9.1 ergänzt
`Tests/AusgabenPersistenzTests/Fixtures/SchemaV5/ausgaben-schema-v5.store` samt
`Testhilfen/SchemaV5FixtureDaten.swift`. `MigrationTests.swift` erhält eine fünfte `@Suite`
„Migration SchemaV5 -> SchemaV6“; die vier bestehenden Suiten laufen bis `SchemaV6` durch (T-18a).

---

## 5. Datenintegritätsinvarianten

| ID | Invariante | Durchsetzung |
|---|---|---|
| **I-1** | Eine Änderung der Händler-Standardkategorie verändert nie eine bestehende `Ausgabe`. | Kein Schreibpfad in `HaendlerRepository` berührt `SDAusgabe`; T-14 |
| **I-1a** | Ein Wechsel der Standard-Zahlungsquelle verändert nie eine bestehende `Ausgabe`. | `standardZahlungsquelleSetzen` berührt nur `SDZahlungsquelle`; T-20a |
| **I-2** | Ein Händler ist nur dann Schnellzugriffs-Kandidat, wenn seine Standardkategorie gesetzt, vorhanden und nicht archiviert ist. | `Schnellhaendler.auswahl(...)`; T-16 |
| **I-3** | Kein Codepfad ordnet einen Händler ohne sichtbare Entscheidung zu (K12). | Unveränderter P5-Pfad; Schnellzugriff nur per Tap; T-17 |
| **I-4** | `symbol` und `logo` sind nie gleichzeitig gesetzt. | Validierender `Haendler`-Initialisierer; T-11 |
| **I-5** | Höchstens eine **aktive** Zahlungsquelle trägt `istStandard == true` – auch nach jedem Import und Merge. | `standardZahlungsquelleSetzen(...)` und die Import-Normalisierung, je in einer Transaktion; T-20, T-20b |
| **I-6** | Eine archivierte Zahlungsquelle ist nie die wirksame Standardquelle. | `StandardZahlungsquelle.ermitteln(...)`, Archivierung in derselben Transaktion; T-21 |
| **I-7** | Ein Logo-Deskriptor ohne lesbare Datei führt nie zu einem Absturz und nie zu einer automatischen Datenänderung. | Fallbackkette E-7; T-12 |
| **I-8** | Die Summe aller Posten der Händlerverteilung (inkl. „Ohne Händler“ und „Weitere“) entspricht exakt `Auswertung.gesamtsummeCent(ausgaben)`. | Reine Funktion; T-27 |
| **I-9** | Ein vollständiger Sicherungs-/Wiederherstellungs-Rundlauf rekonstruiert Händler inklusive Standardkategorie, Symbol **und** Logo-Bytes bitgleich. | Formatversion 2; T-23 |
| **I-10** | Ein Logo, das nicht wiederhergestellt werden konnte, wird immer benannt, ist in der Verwaltung sichtbar und durch erneuten Import derselben Sicherung reparierbar – nie stiller Verlust, nie undefinierter Mischzustand. | Vier-Phasen-Ablauf E-9; T-24, T-24a |
| **I-11** | Bestehende Installationen werden bei Migration und App-Start in ihren Stammdaten nicht verändert; es entstehen keine Duplikate. | `.lightweight`-Migration ohne `didMigrate`; Idempotenz von `ErsteinrichtungAbschluss`; T-18, T-25, T-45 |
| **I-12** | Eine gelöschte Ausgabe geht in den Papierkorb, nie sofort endgültig verloren (F-10, K5). | `ausgabe.geloescht(am:)` über `speichern(_:heute:)`; T-08 |
| **I-13** | Kennzahlen, Kategorie- **und** Händlerdiagramm, Listen und Summen einer Ansicht stammen aus derselben geladenen `[Ausgabe]`-Menge desselben `AuswertungsFilterkontext` (UC-09). | Umschaltung ist reiner Anzeigezustand, E-13; T-28 |
| **I-14** | Kein sichtbarer Entwicklungsschlüssel in der Oberfläche. | Prüfschritt E-17 in `scripts/pruefen.sh`; T-31 |
| **I-15** | **Update-Fähigkeit.** Ab der frischen P9.1-Installation ist jeder nachfolgende Gerätebuild ein Update über die vorhandene App, bei dem Kategorien, Unterkategorien, Händler samt Standardkategorien und Logodateien, Ausgaben, Papierkorb, Grabsteine, Zahlungsquellen samt Standardmarkierung und Wiederholungsdaten vollständig erhalten bleiben. Kein Build zwingt zur Neuinstallation oder Neuerfassung. | Stabile Bundle-ID, unveränderte Team-ID (E-16/E-19), Migrationsplan, idempotente Initialisierung; T-44, T-45, T-46, **G-9** |
| **I-16** | `Ausgaben.xcodeproj/project.pbxproj` enthält kein `DEVELOPMENT_TEAM`. | Prüfschritt in `scripts/pruefen.sh`; T-43 |

---

## 6. Fehlerfälle

| Fall | Verhalten |
|---|---|
| Ersteinrichtung schlägt fehl | Fehlerzustand statt leerer App, „Erneut versuchen“, idempotent wiederholbar (E-11) |
| `PhotosPicker` liefert kein Bild / Ladefehler | Deutsche Meldung, Formular bleibt unverändert offen, kein Teilzustand |
| Bild nach Zuschnitt > 256 KB | Einmalige Qualitätsreduktion auf 0,6; danach Ablehnung mit deutscher Meldung (E-5) |
| Bild lässt sich nicht dekodieren | Ablehnung vor jedem Schreibvorgang; bestehendes Logo bleibt unverändert |
| Logodatei schreiben schlägt beim Bearbeiten fehl | Der Händler wird **nicht** gespeichert. Reihenfolge: Datei zuerst schreiben, dann `speichern(...)`; schlägt `speichern` fehl, wird die soeben geschriebene Datei wieder entfernt |
| Logodatei fehlt/beschädigt beim Anzeigen | Fallbackkette E-7, sichtbarer Hinweis in der Verwaltung, keine Datenänderung |
| Import: Logo-Teilfehler (P1 oder P3) | DB-Bestand gültig, betroffene Händler namentlich im Bericht, `.vorherig/` bleibt erhalten, erneuter Import repariert (E-9, I-10) |
| Import: Abbruch **vor** dem DB-Commit | Bestand exakt wie vorher; `.eingehend/` wird verworfen (E-9) |
| Import: Abbruch **nach** dem DB-Commit | Deskriptoren neu, Dateien teilweise; nächster App-Start führt den P4-Abgleich erneut aus und benennt die Lücke (E-9) |
| Import derselben Sicherung ein zweites Mal | Repariert fehlende oder prüfsummenverletzende Logodateien vollständig (T-24a) |
| Merge: Händler gewinnt, Logodatei schlägt fehl | Deskriptor der Gewinnerfassung bleibt gültig, Anzeige nach E-7, Bericht benennt den Händler, erneuter Import repariert |
| Standardkategorie zeigt auf gelöschte Kategorie | `speichern(...)` lehnt ab; Kategorielöschung ist ohnehin durch `nochReferenziert` blockiert (E-1) |
| Standardquelle wird archiviert | Erzwungene, nachvollziehbare Entscheidung vor Abschluss, nie zufällige Auswahl (E-10) |
| Bestand enthält mehrere aktive Standardquellen | Deterministische Auflösung (E-10 Regel 4) plus transaktionale Normalisierung nach jedem Import; kein Absturz |
| Import einer Formatversion-1-Datei | Vollständig lesbar; Händler ohne Standardkategorie/Symbol/Logo (T-22) |
| Import einer Formatversion-3-Datei | Vollständige Ablehnung vor jeder weiteren Verarbeitung (ADR-007 §4.2, unverändert) |
| Ausgabe löschen schlägt fehl | Deutsche Meldung, Ausgabe bleibt unverändert, Formular bleibt offen |
| Lokale `Signing.local.xcconfig` fehlt | `#include?` übergeht die Zeile; Simulator-Build und Prüfkette laufen, Gerätebuild meldet die fehlende Team-ID über Xcodes reguläre Signing-Fehlermeldung (E-16) |
| Migration `SchemaV5` → `SchemaV6` schlägt auf dem Gerät fehl | Rückweg ist `Migrationssicherung/vor-oeffnen.store` plus die vor Stopp B erzeugte JSON-Sicherung (E-19, R-2) |

---

## 7. Bildgrenzen, Speicherverbrauch und Bereinigung

- Ablage `Application Support/Haendlerlogos/<haendlerUUID>.jpg`, Dateischutzklasse `.complete`
  (ADR-008 §4.3), außerhalb der Datenbank und außerhalb von `Sicherungen/`.
- Arbeitsverzeichnisse `Haendlerlogos.eingehend/` und `Haendlerlogos.vorherig/` ausschließlich für
  den Importablauf (E-9).
- Grenzen: 512×512 px, JPEG 0,8, ≤ 256 KB je Datei (E-5).
- **Löschen eines Händlers** (nur möglich, solange keine Ausgabe ihn referenziert): Logodatei wird im
  selben Vorgang entfernt.
- **Archivieren eines Händlers:** Logodatei bleibt erhalten – ein archivierter Händler bleibt in
  Historie und Auswertung sichtbar (UC-07).
- **Verwaiste Dateien:** Best-Effort-Bereinigung beim App-Start, analog `PapierkorbBereinigung`.
  Entfernt ausschließlich Dateien, zu deren UUID **keine** `SDHaendler`-Zeile existiert. Überspringt
  `.eingehend/` und `.vorherig/` und läuft **nie** unmittelbar nach einem Import (T-33).
- **App-Neuinstallation:** Der Container ist leer, alle Logodateien sind weg. Der Rückweg ist der
  JSON-Import (Format 2) – deshalb ist E-4 verpflichtend. Siehe die Warnung in E-19.
- **Spätere CloudKit-Kompatibilität (ADR-004, nicht Teil von P9.1):** Der Deskriptor mit `pruefsumme`
  liegt im synchronisierbaren Record, die Bytes liegen daneben. P13 kann daraus ein `CKAsset` je
  Händler ableiten oder die Bytes lokal halten und über die Prüfsumme nachladen. Beide Wege bleiben
  offen; keiner wird vorweggenommen.

---

## 8. Datenschutz

- Kein Netzwerkzugriff, kein Download, keine externe Bildquelle (ADR-008).
- Kein `NSPhotoLibraryUsageDescription`, kein `PHPhotoLibrary`-Zugriff (E-6).
- Kein Speichern des unbearbeiteten Originalfotos (E-5).
- Logos enthalten potenziell personenbezogene Bildinhalte. Die bestehende Exportwarnung wird um den
  Hinweis ergänzt, dass die Sicherung nun auch Händlerlogos im Klartext enthält.
- Keine Protokollierung von Dateinamen, Händlernamen oder Bildinhalten (ADR-008 §4.5).
- **Keine persönlichen Signing-Daten im Repository** (E-16, I-16).

---

## 9. Lokalisierung und Accessibility

**Lokalisierung.** Verfahren und Prüfabgrenzung vollständig in E-17. Inhaltlich zu beheben: D-1
(`ausgabenliste.filter.zeitraum.titel`), D-3 (fünf eigene Chart-Schlüssel), D-4 (beide
`%lld`-Schlüssel auf `translated`); alle neuen P9.1-Texte mit `state: translated`.

**Accessibility.**

- Logo und Symbol sind **nie** alleiniger Bedeutungsträger. Jeder Händler-Schnellzugriff, jede
  Auswertungszeile und jede Übersichtszeile führt Händlername und Kategorie als Text.
- Das Bild erhält `.accessibilityHidden(true)`; die umgebende Zeile trägt ein zusammengesetztes
  `accessibilityLabel` („Aldi, Lebensmittel, 24,90 €“).
- Der Zuschnitt-Bildschirm ist mit VoiceOver bedienbar: Zoom und Position zusätzlich über
  `accessibilityAdjustableAction`; „Übernehmen“/„Abbrechen“ sind reguläre Schaltflächen.
- Dynamic Type: Schnellzugriffs-Kacheln verwenden `ViewThatFits`/`lineLimit(2)` statt fester Höhen.
- Kontrast und reduzierte Bewegung unverändert respektiert; keine neuen Animationen außer dem
  bestehenden `.animation(.default, value:)`-Muster.

---

## 10. Pflicht-Tests

### 10.1 Domäne (`AusgabenDomainTests`, Swift Testing, ohne SwiftData)

| ID | Test |
|---|---|
| T-01 | `Schnellhaendler.auswahl`: leere Menge, ein Kandidat, mehr Kandidaten als Plätze |
| T-02 | …: Händler ohne Standardkategorie ist nie Kandidat |
| T-03 | …: Händler mit archivierter Standardkategorie ist nie Kandidat |
| T-04 | …: archivierter Händler ist nie Kandidat |
| T-05 | …: Tie-Break bei identischer Nutzungszahl ist über mehrere Prozessläufe deterministisch |
| T-06 | `StandardZahlungsquelle.ermitteln`: markierte Quelle / genau eine aktive / keine / mehrere markierte (deterministisch) / markierte, aber archivierte Quelle |
| T-06a | `StandardZahlungsquelle`-Normalisierung: mehrere Markierungen werden auf genau eine reduziert; Markierung an archivierter Quelle wird gelöscht |
| T-07 | `AusgabenNutzungszaehler.zaehleHaendlerNutzung`: Ausgaben ohne Händler zählen nirgends mit |
| T-08 | `Ausgabe.geloescht(am:)`/`wiederhergestellt()` unverändert korrekt (Regression zu D-6) |
| T-09 | `Auswertung.verteilungNachHaendler`: leere Menge → leer |
| T-10 | …: „Ohne Händler“ erscheint als eigener Posten und verschwindet nie |
| T-11 | `Haendler`-Initialisierer lehnt `symbol` **und** `logo` gleichzeitig ab |
| T-26 | `Auswertung.topNMitRest`: n größer als die Anzahl / genau n / n = 0 / Gleichstand an der Grenze |
| T-27 | …: Summe aller Posten inkl. „Weitere“ = Gesamtsumme (Zufallsmengen mit festem Seed) |
| T-29 | `SicherungsDatei` Codable-Rundlauf mit Logos, leerer Logoliste und Format 1 |

### 10.2 Persistenz (`AusgabenPersistenzTests`)

| ID | Test |
|---|---|
| T-12 | `HaendlerMapping`: Deskriptor hin und zurück; fehlende Datei ändert den Datensatz nicht |
| T-13 | …: unvollständige Logo-Feldkombination wird als Lesefehler gemeldet, nicht still verworfen |
| T-14 | Ändern der `standardKategorieID` lässt **jede** bestehende `SDAusgabe`-Zeile unverändert (Werte vorher/nachher verglichen) |
| T-15 | `HaendlerRepository.speichern` lehnt eine unbekannte `standardKategorieID` ab |
| T-16 | Schnellzugriffs-Kandidatenfilter gegen echte Persistenz (archivierte Kategorie/Händler) |
| T-17 | Kein Schreibpfad ordnet ohne übergebene Entscheidung einen Händler zu (K12-Regression) |
| T-18 | **Migration `SchemaV5` → `SchemaV6`** gegen den neuen Fixture-Store: Datenwerte aller Entitäten geprüft; neue Attribute tragen ihre Vorgabewerte; keine Zahlungsquelle ist Standard; kein Händler hat eine Standardkategorie |
| T-18a | Die vier bestehenden Migrationssuiten (V1→, V2→, V3→, V4→) laufen bis `SchemaV6` durch |
| T-19 | `ErsteinrichtungAbschluss` mit „Bar“: einmalig, atomar, `save()` genau einmal; Wiederholung nach injiziertem Fehler ohne Teilzustand und ohne doppelte „Bar“ |
| T-20 | `standardZahlungsquelleSetzen`: danach trägt höchstens eine aktive Zeile das Flag; injizierter Fehlschlag hinterlässt keinen Teilzustand (geprüft über denselben **und** einen frischen `SwiftDataSpeicher`) |
| T-20a | Ein Standardwechsel lässt **jede** bestehende `SDAusgabe.zahlungsquelleID` unverändert (I-1a) |
| T-20b | Import mit widersprüchlichen Standardmarkierungen: Normalisierung läuft in derselben Transaktion; injizierter Fehlschlag rollt Import **und** Normalisierung gemeinsam zurück |
| T-21 | Archivieren der Standardquelle mit Umsetzung auf eine andere läuft in **einer** Transaktion |
| T-22 | Import einer Formatversion-1-Datei gelingt vollständig |
| T-23 | **Vollständiger Rundlauf** Export → Import in eine leere Installation: Händler mit Standardkategorie, Symbol, Logo; Logodatei bitgleich (Prüfsumme verglichen) |
| T-24 | Import mit nicht schreibbarem Logoverzeichnis: DB-Bestand vollständig, **alle** Logofehler gemeldet (nicht nur der erste), `.vorherig/` bleibt erhalten |
| T-24a | **Reparatur:** Nach einem erzwungenen Logo-Teilfehler stellt ein erneuter Import derselben Sicherung alle Dateien vollständig und prüfsummenrichtig wieder her (I-10) |
| T-24b | Abbruch **vor** dem DB-Commit lässt Deskriptoren und Live-Dateien exakt unverändert; `.eingehend/` wird verworfen |
| T-25 | Bestandsinstallation (nicht leerer Kategorienbestand) durchläuft Migration und App-Start, ohne dass eine Stammdatenzeile verändert wird, „Bar“ entsteht oder eine Zahlungsquelle dupliziert wird |
| T-32 | Merge-Import: Händler mit unterschiedlicher Logo-Prüfsumme und Revision – der Gewinner bringt sein Logo mit, der Verlierer hinterlässt keine verwaiste Datei |
| T-33 | Verwaisten-Bereinigung entfernt nur Dateien ohne zugehörige `SDHaendler`-Zeile und rührt `.eingehend/`/`.vorherig/` nicht an |
| **T-44** | **Update-Simulation SchemaV5 → SchemaV6:** dateibasierter Store mit vollständigem Bestand (Kategorien, Unterkategorien, Händler, Zahlungsquellen, Ausgaben, **Papierkorb**, **Grabsteine**, Wiederholungsdaten) wird geschlossen, mit `SchemaV6` erneut geöffnet und Feld für Feld gegen den Ausgangsbestand verglichen – nichts fehlt, nichts ist verändert (I-15) |
| **T-45** | **Zweiter Start auf befülltem `SchemaV6`-Bestand:** Store mit gesetzter Standardquelle, Händler-Standardkategorien und Logo-Deskriptoren wird geschlossen und erneut geöffnet; anschließend laufen alle Startpfade (Ersteinrichtung, Papierkorb-Bereinigung, Wiederholungslauf, Verwaisten-Bereinigung). Ergebnis: keine Duplikate, Standardmarkierung erhalten, Standardkategorien erhalten, Logodateien und Deskriptoren erhalten (I-15) |
| **T-46** | Wiederholtes Öffnen/Schließen über drei aufeinanderfolgende Zyklen verändert den Bestand nicht (Nachweis der Idempotenz über mehrere „Updates“ hinweg) |

### 10.3 Leistung (`AuswertungsPerformanceTests`, K14)

| ID | Test |
|---|---|
| T-34 | Auswertungsaggregat **inklusive** Händlerverteilung gegen den 25.000-Ausgaben-Referenzbestand, Zielwert unverändert **< 250 ms** (Median aus fünf Läufen nach Warm-up). **Wird unmittelbar in Schritt 10 ausgeführt, nicht erst am Schluss** (Stopp D) |
| T-35 | `HaendlerRepository.alle(einschliesslichArchivierter: true)` gegen 300 Händler mit Logo-Deskriptoren < 20 ms (Nachweis, dass keine Bilddaten geladen werden) |

**Verbindliche Regel:** Verfehlt T-34 den unveränderten 250-ms-Zielwert, gilt **sofort
`REPLAN_REQUIRED`**. Der Zielwert wird nicht angepasst.

### 10.4 Prüfkette und Oberfläche

| ID | Test |
|---|---|
| **T-43** | `scripts/pruefen.sh` bricht ab, sobald `project.pbxproj` das Wort `DEVELOPMENT_TEAM` enthält (I-16) |
| T-31 | `scripts/pruefen.sh` bricht bei einem unübersetzten **Entwicklungsschlüssel** ab und bei einem im Code verwendeten, im Katalog fehlenden Schlüssel; deutscher Quelltext und `%`-Formatzeichenfolgen lösen **keinen** Abbruch aus (E-17) |
| T-30 | **Regression:** Alle bestehenden Zeitraum-Sheet-, Filter-, Wiederöffnungs- und Initialisierungstests aus `AusgabenListeFilterUITests` und `AuswertungenUITests` laufen unverändert grün |
| T-36 | Frischer Start ohne Einrichtungsbildschirm: Tab-Leiste erscheint direkt, Standardkategorien und „Bar“ existieren, „Bar“ ist Standard |
| T-37 | Händler anlegen mit Standardkategorie, Schnellzugriff erscheint, Tap speichert mit Händler, Kategorie und Standardquelle |
| T-38 | Händler-Standardkategorie ändern → bestehende Ausgabe zeigt unverändert die alte Kategorie |
| T-39 | Bearbeiten-Formular: „In den Papierkorb“ verschiebt die Ausgabe, sie erscheint im Papierkorb und lässt sich wiederherstellen |
| T-40 | Zeitraumzeile erscheint genau einmal je Ansicht; „Anderer Monat“ zeigt den konkreten Monat als Unterzeile; kein Entwicklungsschlüssel sichtbar |
| T-28 | **UC-09-Nachweis:** Die Umschaltung „Kategorien \| Händler“ löst **keinen** neuen Repository-Aufruf aus (Zählung über einen zählenden Speicher-Doppelgänger), und beide Ansichten weisen dieselbe Gesamtsumme, Anzahl und denselben aufgelösten Zeitraum aus (I-13) |
| T-41 | Auswertungen: Umschaltung „Kategorien \| Händler“, „Ohne Händler“ sichtbar, Summe der Posten entspricht der Gesamtsumme |
| T-42 | Übersicht: „Jüngste Ausgaben“ zeigt den Händlernamen; Ausgabe ohne Händler zeigt den Kategorienamen |

### 10.5 Manuelle Geräteprüfung (echtes iPhone, verpflichtend)

| ID | Prüfung |
|---|---|
| **G-0** | Nach S-0: Gerätebuild gelingt mit vorhandener `Signing.local.xcconfig`; nach deren Umbenennung schlägt nur der Gerätebuild fehl, während Simulator-Build und `scripts/pruefen.sh` weiterhin durchlaufen |
| **G-1** | `PhotosPicker` öffnet ohne Berechtigungsdialog; kein Eintrag in Einstellungen → Datenschutz → Fotos |
| **G-2** | Zuschnitt: verschieben, hinein- und herauszoomen, Vorschau entspricht der späteren Darstellung, Abbrechen verwirft, Übernehmen speichert |
| **G-3** | Erfassung: Betragsfeld ist beim Öffnen fokussiert, Dezimaltastatur sichtbar |
| **G-4** | Tab-Wechsel weg und zurück nach abgeschlossener Erfassung: keine dauerhaft störende Tastatur |
| **G-5** | Detailformular: jedes fokussierte Feld scrollt über die Tastatur; Händler- und Notizfeld bleiben sichtbar; Tastatur schließen, Fokuswechsel, Abbrechen und Speichern verhalten sich korrekt |
| **G-6** | Kaltstart bis Erfassungsbereitschaft < 1,5 s (K14) – ohne Einrichtungsbildschirm gemessen |
| **G-7** | Sicherung erzeugen, App löschen, neu installieren, wiederherstellen: alle Händlerlogos sind zurück |
| **G-8** | Dynamic Type auf größter Stufe und VoiceOver über Schnellzugriffe, Händlerverwaltung und Zuschnitt |
| **G-9** | **Update-Prüfung (I-15), verpflichtend:** frische P9.1-Version installieren → Kategorien, Händler mit Standardkategorie **und eigenem Logo**, Ausgaben, eine Papierkorb-Ausgabe und eine abweichende Standard-Zahlungsquelle anlegen → **nachfolgenden Build ohne Löschen** über die vorhandene Installation spielen → vollständigen Bestand kontrollieren: alle Ausgaben, Stammdaten, Papierkorb, Standardquelle, Händler-Standardkategorien und **sichtbare Logos** unverändert vorhanden, keine Duplikate |
| **G-10** | Vor jedem später doch notwendigen Löschen: JSON-Sicherung (Format 2) erzeugen und ihre Wiederherstellbarkeit **einschließlich Logos** prüfen (E-19) |

---

## 11. Betroffene Dateien und Module (Schätzung)

**`Sources/AusgabenDomain/`** – 10 geändert, 6 neu:
`Entitaeten/Haendler.swift`, `Entitaeten/Zahlungsquelle.swift`, `Erfassung/AusgabenNutzungszaehler.swift`,
`Auswertung/Auswertung.swift`, `Repositories/HaendlerRepository.swift`,
`Repositories/ZahlungsquelleRepository.swift`, `Einrichtung/StammdatenEinrichtung.swift`,
`Sicherung/SicherungsDatei.swift`, `Sicherung/ExportErzeugung.swift`,
`Sicherung/ImportOrchestrierung.swift` · **neu:** `Entitaeten/HaendlerLogo.swift`,
`Erfassung/Schnellhaendler.swift`, `Einrichtung/StandardZahlungsquelle.swift`,
`Sicherung/HaendlerLogoFassung.swift`, `Repositories/HaendlerLogoSpeicher.swift`,
`Repositories/DateibasierterHaendlerLogoSpeicher.swift`

**`Sources/AusgabenPersistenz/`** – 7 geändert, 1 neu:
`Schema/AktuellesSchema.swift`, `Schema/AusgabenMigrationPlan.swift`, `Mapping/HaendlerMapping.swift`,
`Mapping/ZahlungsquelleMapping.swift`, `HaendlerRepository+SwiftDataSpeicher.swift`,
`ZahlungsquelleRepository+SwiftDataSpeicher.swift`, `ImportSchreiber+SwiftDataSpeicher.swift` ·
**neu:** `Schema/SchemaV6.swift`

**`Ausgaben/` (App)** – 11 geändert, 5 neu, 1 gelöscht:
`AusgabenApp.swift`, `Erfassung/ErfassungAnsicht.swift`, `Erfassung/ErfassungDetailAnsicht.swift`,
`Verwaltung/VerwaltungAnsicht.swift`, `Verwaltung/ZahlungsquelleDetailAnsicht.swift`,
`Verwaltung/StammdatenAuswahl.swift`, `AusgabenListe/AusgabenListeAnsicht.swift`,
`AusgabenListe/AusgabenListeFilterleiste.swift`, `Auswertungen/AuswertungenAnsicht.swift`,
`Uebersicht/UebersichtAnsicht.swift`, `Infrastruktur/AppRepositories.swift`, `Localizable.xcstrings` ·
**neu:** `Verwaltung/HaendlerAnsicht.swift`, `Verwaltung/HaendlerDetailAnsicht.swift`,
`Verwaltung/HaendlerLogoZuschnittAnsicht.swift`, `Verwaltung/HaendlerDarstellung.swift`,
`Erfassung/SchnellhaendlerRaster.swift` · **gelöscht:** `Einrichtung/EinrichtungAnsicht.swift`

**Konfiguration und Prüfkette** – **neu:** `Konfiguration/Signing.xcconfig` (versioniert),
`Konfiguration/Signing.local.xcconfig.beispiel` (versioniert),
`Konfiguration/Signing.local.xcconfig` (ignoriert, nur lokal),
`scripts/xcstrings_werkzeug.py` · **geändert:** `.gitignore`, `scripts/pruefen.sh`,
`Ausgaben.xcodeproj/project.pbxproj` (S-0: vier Änderungen nach E-16; ab Schritt 6 zusätzlich die
neuen Quelldateien)

**Tests** – neu: `Schnellhaendler`-, `StandardZahlungsquelle`-, `HaendlerAnteil`-Suiten,
`SchemaV5FixtureDaten.swift`, `Fixtures/SchemaV5/`, `HaendlerLogoSpeicherTests`,
`UpdateFaehigkeitTests` (T-44 bis T-46), `HaendlerVerwaltungUITests`,
`SchnellerfassungHaendlerUITests` · **gelöscht:** `EinrichtungUITests.swift`

**Doku** – `docs/01_…` (F-01, Kapitel 4), `docs/02_…`, `docs/architecture/persistenz-schema.md`
(SchemaV6, Fixture, Logo-Ablage, Update-/Löschwarnung), `docs/architecture/repository-vertraege.md`,
`docs/architecture/systemuebersicht.md`, `docs/architecture/projektstruktur.md`,
`docs/testing/README.md` (Update-Prüfung G-9, Löschwarnung), `docs/decisions/ADR-007`
(Formatversion 2) · **neu:** `docs/decisions/ADR-011-haendlerlogos.md`,
`docs/decisions/ADR-012-lokale-signing-konfiguration.md`

---

## 12. Implementierungsreihenfolge, Commit- und Stopp-Punkte

| Nr. | Inhalt | Commit-Grenze | Prüfung |
|---|---|---|---|
| **0** | **S-0 Signing-Konfiguration** (E-16): `.xcconfig`-Paar, `.gitignore`, vier `project.pbxproj`-Änderungen inkl. Entfernen der beiden `DEVELOPMENT_TEAM`-Zeilen, Prüfschritt, ADR-012 | `P9.1 Schritt 0: Lokale Signing-Konfiguration` | T-43, G-0, `pruefen.sh` |
| **1** | **Defekte zuerst:** D-1, D-3, D-4 (E-17-Verfahren + Prüfschritt), D-2 (Zeitraumzeile, E-15) | `P9.1 Schritt 1: Lokalisierungs- und Zeitraum-Defekte` | T-30, T-31, T-40 |
| **2** | D-5 (Fokus), D-6 („In den Papierkorb“), D-7 (Tastaturführung am Gerät ermittelt) | `P9.1 Schritt 2: Erfassungsfokus und Papierkorb-Aktion` | T-08, T-39, G-3, G-4, G-5 |
| **3** | `SchemaV6` + Migration + Fixture `SchemaV5` + Domänenfelder, noch ohne UI | `P9.1 Schritt 3: SchemaV6 und Migration` | T-11 bis T-15, T-18, T-18a, T-44 |
| **4** | Standard-Zahlungsquelle: Ermittlung, Normalisierung, `standardZahlungsquelleSetzen`, Verwaltungs-UI, Vorbelegung | `P9.1 Schritt 4: Standard-Zahlungsquelle` | T-06, T-06a, T-20, T-20a, T-20b, T-21 |
| **5** | Wegfall der Ersteinrichtung, „Bar“ bei Neuinstallation, Doku F-01 | `P9.1 Schritt 5: Ersteinrichtung entfällt` | T-19, T-25, T-36, T-45, T-46, G-6 |
| **6** | Händlerverwaltung ohne Logo: Bereich, Standardkategorie, Symbole, Archivierung | `P9.1 Schritt 6: Händlerverwaltung` | T-15, T-16, T-38 |
| **7** | Logos: `HaendlerLogoSpeicher`, `PhotosPicker`, Zuschnitt, Fallbacks, Bereinigung | `P9.1 Schritt 7: Händlerlogos` | T-12, T-13, T-33, G-1, G-2 |
| **8** | **Backup/Restore mit Logos:** Formatversion 2, Vier-Phasen-Ablauf, Bericht, Reparatur | `P9.1 Schritt 8: Sicherung mit Händlerlogos` | T-22, T-23, T-24, T-24a, T-24b, T-29, T-32, G-7 |
| **9** | Händler-Schnellzugriffe in der Erfassung | `P9.1 Schritt 9: Händler-Schnellzugriffe` | T-01 bis T-05, T-07, T-17, T-37 |
| **10** | **Händlerauswertung + Übersicht mit Händlername; T-34 und T-35 unmittelbar danach** | `P9.1 Schritt 10: Händlerauswertung und Übersicht` – **wird erst committet, wenn T-34 den 250-ms-Zielwert einhält** | T-09, T-10, T-26 bis T-28, **T-34**, T-35, T-41, T-42 |
| **11** | Abschlussmessung und Dokumentation | `P9.1 Schritt 11: Abschlussmessung und Dokumentation` | Wiederholung T-34/T-35, Doku vollständig |

**Verbindliche Stopp-Punkte:**

- **Stopp A – erreicht und abgeschlossen:** Plan und Akzeptanzmatrix liegen vor, die unabhängige
  Gegenprüfung lautet `APPROVED`, und alle Benutzerentscheidungen sind getroffen (Abschnitt 15).
  Schritt 0 ist damit freigegeben und beginnt in einer eigenen Implementierungssitzung.
- **Stopp B – nach Schritt 3:** Die Migration ist der schwerst reversible Teil. Vor Schritt 4 wird die
  Migration auf dem echten Gerät geprüft. Da die aktuelle Installation ohnehin gelöscht wird (E-18),
  ist dies der Übergang zur frischen P9.1-Installation; **ab hier gilt I-15**.
  **Nachtrag (Schritt 4):** Der Benutzer hat Stopp B ausdrücklich zurückgestellt; Schritt 4 wurde ohne
  Gerätebuild und ohne diese Prüfung umgesetzt. Stopp B bleibt zusammen mit G-0 und G-3 bis G-5 offen
  und wird beim nächsten gewünschten iPhone-Build nachgeholt. Kein Dokument behauptet einen bestandenen
  Gerätecheck; die Zurückstellung ist in `docs/testing/README.md` (Abschnitt „Testgruppen in P9.1
  Schritt 4") festgehalten.
- **Stopp C – nach Schritt 8:** Vollständiger Sicherungs-/Wiederherstellungsweg mit Logos am Gerät
  (G-7) einschließlich eines erzwungenen Teilfehlers und seiner Reparatur (T-24a).
- **Stopp D – innerhalb von Schritt 10:** T-34 wird unmittelbar nach Einführung der Händlerauswertung
  und ihres zusätzlichen Datenzugriffs ausgeführt. **Überschreitet der Median 250 ms, gilt sofort
  `REPLAN_REQUIRED`** – Schritt 10 wird nicht committet, und die Ursache wird wie in P9 in einem
  eigenen Befunddokument analysiert.
- **Stopp E – nach Schritt 11:** Verbindlicher, unabhängiger Opus-Review (Abschnitt 14). Davor die
  Geräteprüfung **G-9** (Update ohne Löschen), weil sie die Kernzusicherung I-15 belegt.

---

## 13. Risiken

| ID | Risiko | Wirkung | Gegenmaßnahme |
|---|---|---|---|
| **R-1** | K14-Marge ist bereits knapp (236–243 ms gegen 250 ms); S-9 fügt einen weiteren Repository-Aufruf hinzu | T-34 schlägt fehl → `REPLAN_REQUIRED` | Händlerstammdaten gemeinsam mit den Kategorien in **einem** zusätzlichen Aufruf laden; reicht das nicht, die in `persistenz-schema.md` beschriebene, zurückgestellte Optimierung (`monatsverlauf`/`tagesansicht` auf einen Gruppierungsdurchlauf) vorziehen. Messung liegt in Schritt 10, nicht am Schluss (Stopp D) |
| **R-2** | Migration schlägt auf dem Gerät fehl | Datenverlust | Stopp B; `Migrationssicherung/vor-oeffnen.store` existiert bereits; ab I-15 zusätzlich vor jedem Update eine JSON-Sicherung |
| **R-3** | Formatversion 2 ist von einer älteren App-Fassung nicht lesbar | Wiederherstellung auf einem älteren Build unmöglich | Bewusst akzeptiert (ADR-007 §4.2). Vor Schritt 8 eine Format-1-Sicherung aufbewahren |
| **R-4** | Bis zu 24 MB große Sicherungsdateien | Export/Import langsam, `Data`-Spitzen | Harte Bildgrenze (E-5); Größenhinweis beim Export; T-23 mit 300 Logos messen |
| **R-5** | D-7 ist am Simulator nicht reproduzierbar | Blindes Nachbessern | Ursache zwingend am Gerät ermitteln (G-5), erst danach ändern |
| **R-6** | Zuschnitt ohne Systemvorlage | Fehleranfällige Transformationsmathematik | Quellrechteck-Berechnung als reine, testbare Funktion von der Gestenansicht trennen (E-6) |
| **R-7** | Xcode formatiert `.xcstrings` bei jeder Geräteinstallation neu | Wiederkehrendes Diff-Rauschen | `scripts/xcstrings_werkzeug.py normalisieren` vor jedem Commit; semantischer Vergleich als Prüfnachweis (E-17) |
| **R-8** | Xcode schreibt `DEVELOPMENT_TEAM` in `project.pbxproj` zurück, sobald das Team in der UI berührt wird | Persönlicher Wert würde erneut committebar | Prüfschritt T-43 bricht die Prüfkette ab (I-16); nach S-0 den Signing-Reiter nicht mehr anfassen |
| **R-9** | **Wechsel der Team-ID oder der Bundle-ID bricht den Update-Pfad** – iOS behandelt die App dann als andere App | Erzwungene Neuinstallation, Totalverlust des Containers, direkter I-15-Bruch | Bundle-ID unverändert (Abschnitt 0.2); Team-ID in der lokalen Datei fest; G-9 prüft den Update-Pfad tatsächlich, statt ihn anzunehmen |
| **R-10** | Ein Logo-Teilfehler bleibt unbemerkt, weil der Bericht überlesen wird | Fehlendes Logo fällt erst spät auf | Zusätzlich zur Berichtsliste ein dauerhafter Hinweis „Logo nicht lesbar“ in der Händlerverwaltung (E-7); Reparatur jederzeit durch erneuten Import (T-24a) |

---

## 14. Warum ein unabhängiger Opus-Review verbindlich ist

Nach CLAUDE.md §8 und §14 ist ein ausdrücklich beauftragter, rein lesender Opus-Review bei riskanten
oder schwer reversiblen Paketen Pflicht. P9.1 erfüllt fünf dieser Kriterien:

1. **Persistenzmigration** auf `SchemaV6` mit der Zusicherung dauerhafter Update-Fähigkeit (I-15).
2. **Bildspeicherung außerhalb der Datenbank** mit eigener Lebensdauer, eigenen Fehlerfällen und einer
   Konsistenzbeziehung, die die Datenbank nicht durchsetzen kann.
3. **Backup/Restore-Formatwechsel** (Version 1 → 2) – der einzige Schutz gegen Totalverlust
   (ADR-007 §1).
4. **Zentrale Schnellerfassung** – der Kernablauf des Produkts (Kapitel 4).
5. **Projektkonfigurationsänderung** (S-0), von der die Installierbarkeit auf dem Gerät abhängt.

**Auftrag an den Reviewer (Stopp E):** Prüfung gegen genau diese Matrix – Scope vollständig umgesetzt,
Invarianten I-1 bis I-16 tatsächlich durchgesetzt, Pflicht-Tests vorhanden **und aussagekräftig**,
Migration und Backup/Restore ohne stillen Datenverlust, I-15 belegt statt behauptet, ADR-004-Auflagen
gewahrt, keine Scope-Überschreitung (kein Redesign, kein CloudKit, keine allgemeine
Projektumstrukturierung). Leitfrage nach CLAUDE.md §8: „Welche Fehler könnte diese Implementierung
enthalten, die durch die aktuellen Tests nicht entdeckt werden?“ Ergebnis ausschließlich `APPROVED`,
`REVISION_REQUIRED` oder `REPLAN_REQUIRED`; Ablage durch den Hauptagenten unter
`docs/reviews/p9-1-review.md`.

Für die Planung selbst wurden auftragsgemäß **keine** Worker oder Subagents eingesetzt.

---

## 15. Getroffene Benutzerentscheidungen

**Es verbleibt keine offene Entscheidung.** Alle acht zur Prüfung vorgelegten Punkte sind
verbindlich entschieden und in die zugehörigen Entscheidungen und Tests eingearbeitet.

| Punkt | Entscheidung | Wirksam in |
|---|---|---|
| **D-A** – Umgang mit `DEVELOPMENT_TEAM` | **Entfällt.** Persönliche Signing-Daten werden nicht eingecheckt. | E-16, S-0, I-16, T-43 |
| **D-B** – xcstrings-Formatierung | **Entfällt.** Kein Commit mit dem vollständigen Formatierungsdiff; verlustfreie Normalisierung plus gezielte semantische Korrekturen. | E-17, T-31 |
| **D-C** – Bestandsinstallation | **Entschieden:** Die aktuelle Testversion wird vor dem ersten P9.1-Gerätebuild einmalig gelöscht. Kein „Bar“-Backfill, keine Sondermigration für die jetzigen Testdaten. Ab der frischen Installation gilt I-15. | E-18, E-19, I-15 |
| **D-D** – Atomarität der Logo-Wiederherstellung | **Entschieden:** Vier-Phasen-Ablauf, Datenbank atomar zuerst, Logodateien danach mit sichtbarem Bericht und Reparaturzusicherung. Bleibt dem Opus-Reviewer ausdrücklich zur Prüfung vorgelegt, weil es die einzige bewusste Abweichung von der sonst durchgängigen Alles-oder-nichts-Linie ist. | E-9, I-10, T-24, T-24a, T-24b |
| **D-E** – Anzahl der Händler-Schnellzugriffe | **Entschieden: maximal 4**, in einer **eigenen Zeile** unterhalb der Kategorie-Schnellaktionen. Die Kategorien behalten dadurch unverändert ihre bis zu 8 Plätze; F-04 („sechs bis acht Aktionen“) kann durch Händler nie unterschritten werden. Festgehalten als Konstante `Schnellhaendler.standardMaxAnzahl`. | E-12, S-3, T-01, T-05 |
| **D-F** – Zeitpunkt des Redesigns | **Entschieden:** App-Icon und allgemeines visuelles Redesign bleiben außerhalb von P9.1 und werden **nach dessen Geräteprüfung** als eigenes Paket **P9.2** geplant. Die Logo-Kantenlänge von 512 px ist bewusst so gewählt, dass ein späteres, größeres Layout keine Neuerfassung der Bilder erzwingt. | Nicht-Scope §2.2, E-3, E-5 |
| **D-G** – Ablageort der Signing-Dateien | **Entschieden: Verzeichnis `Konfiguration/`.** Hält die Projektwurzel frei und macht den Zweck ohne Kommentar lesbar. | E-16, Abschnitt 11 |
| **D-H** – Deployment-Ziel-Inkonsistenz | **Entschieden: in P9.1 nicht verändern.** Projektebene 26.5, App-Ziel 26.0, Testziele 26.5 bleiben unangetastet und werden ausschließlich als Folgearbeit dokumentiert (Abschnitt 0.2). Eine Vereinheitlichung wäre eine Projektänderung ohne P9.1-Bezug und berührte den Nicht-Scope „keine allgemeine Umstrukturierung“. | Abschnitt 0.2, Nicht-Scope §2.2 |

### Dokumentierte Folgearbeit (nicht Teil von P9.1)

- Vereinheitlichung der Deployment-Ziele (D-H).
- Ein geteiltes `*.xcscheme` für reproduzierbare `xcodebuild`-Aufrufe (Abschnitt 0.2).
- Bildvorschau im Import-Konfliktdialog bei abweichenden Logo-Prüfsummen (E-8).
- Paket **P9.2 – App-Icon und visuelles Design** (D-F).
- Die in `docs/reviews/p9-review.md` zurückgestellten P9-Befunde N-3 bis N-10 sowie die
  I-2-Optimierung.

---

## 16. Stand dieser Planungsphase

- Kein Produktivcode geändert.
- Committet wurde ausschließlich dieses Dokument.
- Keine bestehende Arbeitsbaumänderung bereinigt, überschrieben oder zurückgesetzt;
  `project.pbxproj` und `Localizable.xcstrings` bleiben gegenüber ihrem fremden Arbeitsstand
  byte-identisch unverändert und uncommittet (Nachweis über SHA-256 im Arbeitsbericht). Die beiden
  `DEVELOPMENT_TEAM`-Zeilen werden erst in Schritt 0 entfernt, die Lokalisierungsdatei erst in
  Schritt 1 angefasst.
- Kein Worker und kein Subagent eingesetzt.
- Kein Push, kein P10/P11, kein CloudKit, kein App-Icon, kein allgemeines Redesign.
- **Nächster Arbeitsschritt: Schritt 0 (Abschnitt 12) in einer eigenen Implementierungssitzung.**
