# P9.1 Schritt 7 und 8 – gemeinsamer Kurzplan: Händlerlogos und ihre Sicherung

Geprüfter Stand: `cd6340e` (Schritt 5/6 abgeschlossen, Arbeitsbaum sauber). Bezug:
`docs/reviews/p9-1-akzeptanzmatrix.md` – E-3 bis E-9, I-4, I-7 bis I-10, T-12/T-13, T-22 bis T-24b,
T-29, T-32/T-33, Abschnitt 7 (Bildgrenzen und Bereinigung), Stopp C; ADR-007 (§4.1, §4.2, §4.3,
§4.6), ADR-008 (§4.3, §4.4), ADR-009 (Fassungsvergleich), ADR-010 (Modulstruktur).

**Kein neues Akzeptanzmatrix-Dokument.** Dieser Kurzplan ist der gemeinsame Prüfkontext für beide
Schritte, analog `p9-1-schritt-5-kurzplan.md` und `p9-1-schritt-6-kurzplan.md`. Er trifft **keine**
neue Produktentscheidung, sondern legt ausschließlich die Schnittstellen so fest, dass Schritt 7
einen für den Vier-Phasen-Ablauf aus E-9 geeigneten Logo-Speicher bereitstellt.

Beide Schritte werden **getrennt implementiert und getrennt committet**. Schritt 8 beginnt erst nach
dem Schritt-7-Commit und der Eintrittsprüfung (Abschnitt 8).

---

## 1. Warum die Schnittstelle gemeinsam geplant wird

E-9 verlangt für den Import vier Phasen mit Zuständen, die der Logo-Speicher **kennen** muss:
bereitgestellt (`.eingehend/`), live (`Haendlerlogos/`) und zurückgestellt (`.vorherig/`). Würde
Schritt 7 nur „schreiben/lesen/entfernen" liefern, müsste Schritt 8 entweder den Speicher umbauen
oder am Speicher vorbei direkt auf `FileManager` zugreifen – letzteres würde die Invarianten
(Prüfsumme, atomarer Austausch, Dateischutzklasse) umgehen. Deshalb entsteht die **vollständige**
Speicher-API in Schritt 7; Schritt 8 fügt ihr keine Methode hinzu, sondern ruft sie in der von E-9
vorgegebenen Reihenfolge auf.

---

## 2. Verantwortlichkeiten und Modulzuordnung (ADR-010)

| Baustein | Ort | Begründung |
|---|---|---|
| `HaendlerLogoSpeicher` (Vertrag) | `Sources/AusgabenDomain/Repositories/` | Wie `SicherungsVerwaltung`: Dateiablage außerhalb der Datenbank, als Vertrag in der Domäne (ADR-007 §6) |
| `DateibasierterHaendlerLogoSpeicher` | `Sources/AusgabenDomain/Repositories/` | Nur `Foundation`/`FileManager`/`CryptoKit`, **kein** SwiftData, **kein** UIKit – dadurch ohne Simulator testbar |
| `LogoZuschnitt` (reine Zuschnittsmathematik) | `Sources/AusgabenDomain/Erfassung/` | R-6: Quellrechteck-Berechnung getrennt von der Gestenansicht, als reine Funktion testbar |
| `LogoKompression` (Qualitätskaskade + 256-KB-Grenze) | `Sources/AusgabenDomain/Erfassung/` | Die Entscheidungslogik (0,8 → einmalig 0,6 → Ablehnung) ist reine Regel; nur das eigentliche JPEG-Kodieren ist UIKit und wird als Funktion hineingereicht |
| `HaendlerAnzeige` (Fallbackkette E-7 als reine Regel) | `Sources/AusgabenDomain/Entitaeten/` | Die Reihenfolge Logo → Symbol → `storefront` ist eine Regel, keine Ansicht; so ohne UI-Test prüfbar |
| `HaendlerLogoBereinigung` (Verwaiste, T-33) | `Sources/AusgabenDomain/Einrichtung/` | Analog `PapierkorbBereinigung`, wird ausschließlich vom App-Start aufgerufen |
| `HaendlerLogoAufbereiter` (UIKit: dekodieren, zuschneiden, 512er-JPEG) | `Ausgaben/Verwaltung/` | `UIImage`/`CGImage` sind nur im App-Ziel verfügbar; enthält bewusst **keine** eigene Regel, sondern ruft `LogoZuschnitt` und `LogoKompression` |
| `HaendlerLogoZuschnittAnsicht`, `HaendlerDarstellung` | `Ausgaben/Verwaltung/` | Oberfläche |
| `HaendlerLogoFassung`, Formatversion 2 | `Sources/AusgabenDomain/Sicherung/` | Schritt 8 |

Neue Dateien unter `Ausgaben/` benötigen **keine** `project.pbxproj`-Änderung: Das Projekt verwendet
`PBXFileSystemSynchronizedRootGroup` (belegt in Schritt 6 – der Commit `4c1fdf2` fügte zwei neue
App-Quelldateien ohne pbxproj-Diff hinzu). K14-Grenzen und Signing bleiben unberührt.

---

## 3. API des Logo-Speichers (entsteht vollständig in Schritt 7)

```swift
public protocol HaendlerLogoSpeicher: Sendable {
    // --- Live-Bestand (Schritt 7) ---
    func lesen(haendlerID: UUID, deskriptor: HaendlerLogo) async throws -> Data
    @discardableResult
    func schreiben(haendlerID: UUID, daten: Data, kantenlaenge: Int) async throws -> HaendlerLogo
    func entfernen(haendlerID: UUID) async throws
    func vorhandeneLiveDateien() async throws -> Set<UUID>
    func befund(haendlerID: UUID, deskriptor: HaendlerLogo) async -> LogoBefund

    // --- Importphasen nach E-9 (entstehen in Schritt 7, genutzt in Schritt 8) ---
    func bereitstellen(_ logos: [BereitgestelltesLogo]) async -> [LogoDateiFehler]   // P1
    func bereitgestellteVerwerfen() async                                            // Abbruch vor P2
    func uebernehmen(haendlerIDs: [UUID]) async -> [LogoDateiFehler]                 // P3
    func liveVerzeichnisZurueckstellen() async throws                                // P3 (Wiederherstellen)
    func zurueckgestelltesEntfernen() async throws                                   // P4 bei Vollerfolg
    func zurueckgestelltesVorhanden() async -> Bool                                  // P4 / Bereinigungssperre
}
```

**Tragende Eigenschaften:**

- `lesen` prüft die SHA-256-Prüfsumme gegen `deskriptor` und wirft bei Abweichung
  `LogoDateiFehlerArt.pruefsummeAbweichend` – es gibt **keinen** ungeprüften Lesepfad.
- `schreiben` berechnet die Prüfsumme über die übergebenen Bytes, schreibt **atomar** und liefert
  den fertigen `HaendlerLogo`-Deskriptor. Der Aufrufer erfindet nie selbst einen Deskriptor.
- `befund(...)` ist die nicht werfende Prüfung für Anzeige und Abgleich:
  `.gueltig | .fehlt | .pruefsummeAbweichend | .nichtLesbar`.
- Die Phasen-Methoden **sammeln** Fehler (`[LogoDateiFehler]`) und brechen nie beim ersten ab.
  `LogoDateiFehler` ist `Equatable`/`Sendable` und trägt Händler-ID und Fehlerart – damit ist der
  Bericht aus P4 direkt prüfbar und nicht nur eine Zeichenkette.
- Der Speicher ist ein `actor` (wie `DateibasierteSicherungsVerwaltung`): Die drei Verzeichnisse
  tragen keine Transaktionsgarantie, nebenläufige Phasen dürfen sich nicht verschränken.

### Fehlerarten

```swift
public enum LogoDateiFehlerArt: Equatable, Sendable {
    case dateiFehlt
    case pruefsummeAbweichend
    case nichtLesbar          // Datei da, aber nicht lesbar
    case nichtSchreibbar      // Verzeichnis/Datei nicht beschreibbar
    case zuGross(byteGroesse: Int)
    case formatUngueltig(format: String)
    case kantenlaengeUngueltig(kantenlaenge: Int)
}
```

Alle Fälle tragen eine deutsche `errorDescription`; der Bericht setzt sich aus Händlername plus
dieser Beschreibung zusammen.

---

## 4. Verzeichnisse, atomarer Austausch, Dateischutz

Basis ist `Application Support/` (produktiv) bzw. ein isoliertes temporäres Verzeichnis in Tests und
im UI-Test-Speicher (analog `Sicherungen/` in `AusgabenApp.initialisieren()`).

| Verzeichnis | Zweck | Lebensdauer |
|---|---|---|
| `Haendlerlogos/` | **Live.** Genau `<haendlerUUID>.jpg` je Händler mit Logo. Einzige Quelle für Anzeige und Export | dauerhaft |
| `Haendlerlogos.eingehend/` | **P1.** Bereitgestellte, bereits gegen die Prüfsumme verifizierte Bytes eines laufenden Imports | nur während eines Imports; bei Abbruch vor P2 verworfen; nach P3 geleert |
| `Haendlerlogos.vorherig/` | **P3/P4.** Der vor einer vollständigen Wiederherstellung **verschobene** (nicht gelöschte) Live-Bestand | bleibt bestehen, solange der P4-Abgleich Fehler meldet |

- Der Dateiname wird ausschließlich aus `Haendler.metadaten.id` abgeleitet (E-3). Es gibt keinen
  gespeicherten Pfad und keine Pfadangabe im Datenmodell.
- **Atomarer Austausch:** `Data.write(to:options: [.atomic, .completeFileProtection])` für neue Bytes
  (Schreiben in eine Nachbardatei + `rename`), `FileManager.replaceItemAt(_:withItemAt:)` beim
  Übernehmen aus `.eingehend/`. Schlägt der Vorgang fehl, bleibt die vorherige Live-Datei
  unverändert erhalten.
- **Dateischutzklasse `.complete`** (ADR-008 §4.3) über `.completeFileProtection` beim Schreiben und
  zusätzlich als Verzeichnisattribut beim Anlegen der drei Verzeichnisse. Auf macOS (SwiftPM-Tests)
  ist das Attribut wirkungslos, aber nicht fehlerhaft – der Produktivpfad ist iOS.
- **Prüfsummenprüfung:** SHA-256 über den vollständigen Dateiinhalt (`CryptoKit.SHA256`), Hex in
  Kleinschreibung. Nach jedem Schreiben in `.eingehend/` wird die Datei **erneut gelesen** und gegen
  die Prüfsumme geprüft – eine nur im Speicher berechnete Prüfsumme belegt nicht, dass die Datei
  korrekt auf dem Datenträger liegt.

---

## 5. Verhalten bei fehlenden, beschädigten und verwaisten Dateien

| Zustand | Verhalten |
|---|---|
| Deskriptor vorhanden, Datei fehlt | `befund == .fehlt`. Anzeige nach E-7 (Symbol → `storefront`). **Der Datensatz wird nicht verändert**, der Deskriptor bleibt (I-7, E-9-Reparaturanker). Händlerverwaltung zeigt „Logo nicht lesbar" mit „Neu wählen" und „Entfernen" |
| Deskriptor vorhanden, Prüfsumme abweichend | wie oben, `befund == .pruefsummeAbweichend` |
| Datei vorhanden, kein Deskriptor (verwaist) | Bereinigung beim App-Start entfernt sie – **nur** wenn zu ihrer UUID keine `SDHaendler`-Zeile existiert |
| Datei in `.eingehend/` oder `.vorherig/` | Von der Bereinigung **nie** berührt: Sie liest ausschließlich reguläre Dateien direkt in `Haendlerlogos/` und betritt kein anderes Verzeichnis |
| Bereinigung nach einem Import | Findet **nicht** statt. Strukturell: Der einzige Aufruf liegt in `AusgabenApp.initialisieren()`; der Importpfad ruft sie nicht. Zusätzlich meldet `bereinigen(...)` `.uebersprungen`, solange `zurueckgestelltesVorhanden()` gilt |

---

## 6. Übergabe der Logo-Bytes an Export und Import (Schritt 8)

**Formatversion 2**, Erweiterung ausschließlich wie in E-4 entschieden:

```swift
public struct HaendlerLogoFassung: Equatable, Sendable, Codable {
    public let haendlerID: UUID
    public let format: String          // "jpeg"
    public let kantenlaenge: Int       // 512
    public let pruefsumme: String      // SHA-256 hex
    public let datenBase64: String
}

// SicherungsDatei
public static let aktuelleFormatVersion = 2
public let haendlerLogos: [HaendlerLogoFassung]   // decodeIfPresent(...) ?? []
```

- Format 1 bleibt vollständig importierbar (T-22); Format 2 ohne Logos ist gültig; Format 3+ wird
  weiterhin vor jeder anderen Verarbeitung abgelehnt (Invariante 10, unverändert).
- **Export** liest die Bytes genau einmal über `HaendlerLogoSpeicher.lesen(...)`, ausschließlich für
  Händler mit Deskriptor. Ein `.fehlt`/`.pruefsummeAbweichend` wird gesammelt und als vollständiger
  deutscher Bericht angezeigt, nie still übergangen. `HaendlerRepository.alle(...)` bleibt
  unverändert frei von Bilddaten (T-35 bleibt gültig).
- **Größenhinweis** in der Sicherungsansicht: sichtbarer Hinweis auf die mögliche Dateigröße, sobald
  Logos vorhanden sind (E-4/R-4), zusammen mit dem bestehenden Datenschutz-Hinweis (Abschnitt 8 der
  Matrix: die Sicherung enthält nun auch Händlerlogos im Klartext).

**Validierung vor jedem Schreibvorgang** (Reihenfolge fest, alle Fehler gesammelt):
Base64 dekodierbar → Dateigröße ≤ 256 KB → `format == "jpeg"` → `kantenlaenge == 512` →
SHA-256 stimmt → `haendlerID` gehört zu einem Händler des **maßgeblichen Endbestands** → keine
doppelte `haendlerID` in der Liste.

---

## 7. Grenze zwischen Datenbanktransaktion und Dateisystemphasen

Verbindlich nach E-9, identisch für beide Importmodi:

| Phase | Tätigkeit | Zusicherung |
|---|---|---|
| **P1 Bereitstellen** | Alle eingehenden Bytes nach `.eingehend/`, jede Datei einzeln gegen ihre Prüfsumme verifiziert. Alle Fehler gesammelt | Live-Dateien und Datenbank unberührt |
| **P2 Datenbank** | Unverändert genau ein `sichernMitRollback()` (`ImportSchreiber`) | Atomarität **nicht** abgeschwächt; kein Logo-Code innerhalb der Transaktion |
| **P3 Übernehmen** | Nur nach erfolgreichem P2. Zusammenführen: nur die Dateien der tatsächlich gewinnenden Händlerfassungen, je atomar. Wiederherstellen: Live-Verzeichnis zuerst nach `.vorherig/` **verschieben**, dann übernehmen | Vor P2 abgebrochen ⇒ `.eingehend/` verworfen, nichts verändert |
| **P4 Abgleich und Bericht** | Für **jede** Händlerzeile mit Deskriptor: `befund(...)`. Vollständige, namentliche Liste aller Lücken. `.vorherig/` nur bei Vollerfolg entfernen | Ein Dateifehler rollt den Finanzbestand **nie** zurück |

Die Phasen liegen als reiner Ablauf in `HaendlerLogoImportAblauf` (Domäne) und werden von
`ImportAnsicht` in genau dieser Reihenfolge um den bestehenden Schreibvorgang gelegt. Der
Domain-Ablauf erhält den Schreibvorgang als Closure (`() async throws -> Void`) – dadurch ist die
Reihenfolge in Tests direkt beobachtbar, insbesondere „DB-Fehler zwischen Bereitstellung und
Übernahme übernimmt keine Datei".

**Gewinnerauswahl beim Zusammenführen (E-8, ADR-009):** Übernommen wird ausschließlich die Datei
derjenigen Händlerfassung, die im `ZusammenfuehrungsSchreibplan` bzw. im lokalen Bestand tatsächlich
den Endbestand bildet. Konkret: Die Menge der zu übernehmenden IDs ist
`{ h.metadaten.id | h ∈ Endbestand-Händler, h.logo != nil, h.logo!.pruefsumme == eingehende Fassung }`.
Gewinnt die lokale Fassung, bleibt ihre Datei unangetastet und die eingehenden Bytes werden verworfen –
sie erzeugen keine Live-Datei. Logo-Einträge zu unbekannten Händler-IDs werden abgelehnt und
berichtet, nie geschrieben.

---

## 8. Eintrittsprüfung vor Schritt 8

Nach dem Schritt-7-Commit wird kontrolliert und im Abschlussbericht festgehalten:

1. Arbeitsbaum sauber, Schritt-7-Commit vorhanden.
2. Die sechs Live- und sechs Phasen-Operationen aus Abschnitt 3 existieren und sind getestet.
3. `.eingehend/` und `.vorherig/` sind angelegt, benannt und in `docs/architecture/` dokumentiert.
4. Tests decken fehlende Datei, prüfsummenfalsche Datei, nicht schreibbares Verzeichnis und den
   Erhalt des vorherigen Zustands ab.
5. G-1 und G-2 bleiben ausdrücklich als offene Geräteprüfungen dokumentiert.

---

## 9. Tests

### Schritt 7 (SwiftPM: `AusgabenDomainTests`, `AusgabenPersistenzTests`; XCUITest: `HaendlerLogoUITests`)

| Bereich | Fälle |
|---|---|
| Logo-Speicher | schreiben, lesen, ersetzen, entfernen (idempotent); Deskriptor stimmt mit Datei überein |
| Prüfsumme | korrekte SHA-256; manipulierte Datei ⇒ `.pruefsummeAbweichend` beim Lesen **und** im Befund |
| Fehlende Datei | `lesen` wirft, `befund == .fehlt`, Deskriptor bleibt unverändert (T-12) |
| Atomarität | Ersatz bei nicht schreibbarem Verzeichnis schlägt fehl, alte Datei bleibt bit-identisch erhalten |
| Verzeichnisse | `.eingehend/`-Bereitstellung berührt Live nicht; Verwerfen leert nur `.eingehend/`; Zurückstellen verschiebt statt zu löschen |
| `LogoZuschnitt` | Ausgangszustand (zentriert), Verschieben, Mindest-/Maximalzoom, Begrenzung an allen vier Rändern, quer-/hochformatige und quadratische Quellbilder |
| `LogoKompression` | 0,8 reicht (genau ein Aufruf); 0,8 zu groß → 0,6 reicht (genau zwei); beide zu groß → deutscher Fehler (genau zwei); Grenzwert exakt 256 KB zulässig |
| `HaendlerAnzeige` | Logo gültig → Logo; Logo ungültig + Symbol → Symbol; Logo ungültig ohne Symbol → `storefront`; kein Logo, kein Symbol → `storefront` |
| Persistenz | T-12/T-13 aus Schritt 3 geprüft und nur ergänzt, wo Schritt 7 neue Pfade eröffnet: Name-/Kategorieänderung bewahrt Deskriptor **und** Datei |
| Bereinigung (T-33) | entfernt nur Live-Dateien ohne Händlerzeile; lässt `.eingehend/`/`.vorherig/` unberührt; wird bei vorhandenem `.vorherig/` übersprungen; ImportAnsicht ruft sie nicht auf |
| Kein Original | Der Aufbereiter schreibt ausschließlich das zugeschnittene 512er-JPEG; kein Codepfad legt die `PhotosPicker`-Rohdaten ab |
| UI | Logo entfernen (Datei und Deskriptor weg, Symbolauswahl wieder frei); „Logo nicht lesbar" mit beiden Aktionen; Abbrechen im Zuschnitt lässt alles unverändert; Testbild über den Testhook + echten Speicher |

G-1 und G-2 bleiben Geräteprüfungen und werden nicht simuliert.

### Schritt 8

T-22, T-23, T-24, T-24a, T-24b, T-29, T-32, T-33 (erneut mit Arbeitsverzeichnissen) sowie: leere
Logoliste; doppelter Eintrag je Händler-ID; Logo für unbekannten Händler; ungültiges Base64;
falscher SHA-256; falsches Format/falsche Kantenlänge; Dateigrenze überschritten; einzelner und
mehrere Dateifehler; DB-Fehler zwischen P1 und P3; vollständige Wiederherstellung mit vorhandenen
alten Live-Dateien; Merge mit lokalem Gewinner; Merge mit eingehendem Gewinner; erneuter Import nach
fehlender und nach beschädigter Datei; Bericht nennt **alle** betroffenen Händler; `.vorherig/`
bleibt im Fehlerfall tatsächlich erhalten.

Jeder dieser Tests prüft **Dateisystemzustand, Datenbankzustand, Bericht und Reparaturwirkung
direkt** – kein Test leitet Ende-zu-Ende-Sicherheit daraus ab, dass dieselbe interne Funktion
zweimal aufgerufen wurde.

---

## 10. Commit- und Reviewpunkte

| Punkt | Inhalt |
|---|---|
| **Schritt 7** | Nach grünen betroffenen Tests, Simulator-Build und einem ruhigen `scripts/pruefen.sh`-Lauf: Commit `P9.1 Schritt 7: Händlerlogos`. Kein Amend, kein Push. Selbstprüfung genügt – Schritt 7 berührt keine Datenbanktransaktion und keinen Wiederherstellungsweg; ADR-011 hält die Ablage-, Grenz- und Fallbackentscheidungen fest |
| **Schritt 8** | Nach vollständiger Implementierung und Tests **uncommittet stoppen** und genau einen frischen, rein lesenden Opus-Reviewer beauftragen (Matrix Abschnitt 14, CLAUDE.md §8). Ergebnis und Nachbesserung unter `docs/reviews/p9-1-schritt-8-review.md`. Erst nach `APPROVED`: Commit `P9.1 Schritt 8: Sicherung mit Händlerlogos` |
| **Danach** | **Stopp C ist nicht bestanden** – G-7 ist eine Geräteprüfung und wird in dieser Sitzung nicht ausgeführt. Schritt 9 ist nicht freigegeben |

**Nicht Teil dieser beiden Schritte:** Händler-Schnellzugriffe, Händlerauswertung,
Übersichtsänderung, App-Icon/Redesign, automatische Logo-Suche oder Netzwerkzugriff, direkter
`PHPhotoLibrary`-Zugriff, Speichern unbearbeiteter Originalbilder, Schema-, Bundle-ID- oder
Signing-Änderungen, CloudKit, Bildvorschau im Konfliktdialog (dokumentierte Folgearbeit aus E-8).

---

## Nachtrag: Abschlusskorrektur nach dem Opus-Review

Der Kurzplan sah den P4-Abgleich ausschließlich innerhalb des Importablaufs vor. Der Opus-Review hat
das als Befund **B-13** aufgenommen: Die Akzeptanzmatrix sichert in Abschnitt 6 zusätzlich zu, dass
ein **nach dem Datenbank-Commit** abgebrochener Import beim nächsten App-Start erneut abgeglichen und
seine Lücke benannt wird. Der Plan bildete diese Zusicherung nicht ab.

Ergänzt wurden deshalb:

- `HaendlerLogoAbgleich` – der Abgleich als eigener reiner Baustein, genutzt von Phase 4 **und** vom
  App-Start. Keine zweite, abweichende Prüflogik.
- `HaendlerLogoStartpruefung` – der Startlauf samt der Lebenszyklusregel für
  `Haendlerlogos.vorherig/` (Befund **B-8**): aufbewahren genau so lange, wie eine Händlerzeile mit
  Deskriptor keine gültige Datei hat.
- `LogoStartbefund` und der Abschnitt in `SicherungenAnsicht` – die sichtbare, namentliche Meldung.

Ebenfalls nachgezogen: das Kollisionsverhalten beim Zurückstellen (**B-10**, kein stilles Löschen
mehr) und die bezifferte Größengrenze angehefteter Vorab-Sicherungen (**B-9**, jetzt ADR-007 §4.6b).

Keiner dieser Punkte erforderte eine Änderung der Akzeptanzmatrix, des Schemas oder der Merge-Regeln.
