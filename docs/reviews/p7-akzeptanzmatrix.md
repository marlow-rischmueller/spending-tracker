# P7-Akzeptanzmatrix: Wiederkehrende Fachlogik

- Version: 1.2 (Korrekturrunde gegenüber 1.1: die Laufsperre aus Entscheidung 8 war unzureichend –
  reine Aktor-Isolation schließt Reentranz über den `await` in `WiederholungsErzeugung` hinein nicht
  aus; ersetzt durch eine explizite, nicht reentrant wirkende Sperrsemantik über eine verwaltete
  laufende Task. Frühere Korrekturrunde gegenüber 1.0: vollständiger Erzeugungslauf ist eine
  Transaktion über alle Serien statt Pro-Serie-Atomarität; App-Lifecycle-Anstöße sind P7-Scope statt
  P8; `endgueltigLoeschen` aus Invariante 10 entfernt)
- Status: Entwurf, vor Implementierung – fester Prüfkontext für den späteren Opus-Gesamtreview
  (CLAUDE.md §8 „Akzeptanzmatrix und gebündelte Nachbesserung")
- Basis-Commit: `20692d1` (P6 abgeschlossen)
- Bezug: F-11 bis F-16, Kapitel 5 („Wiederholungsregeln im Detail"), UC-03 bis UC-06, ADR-005 (insb.
  §4.5), ADR-006, ADR-009, Spezifikations-Review K1–K4, K9, K10, K13

Dieses Dokument ist ein **Entwurf zur Prüfung**, kein bereits mit dem Benutzer abgestimmter
Beschluss wie bei P6. Abschnitt 1 fasst die wesentlichen Modell- und Architekturentscheidungen
zusammen, die vor der Implementierung bestätigt oder korrigiert werden sollten – sie haben
Auswirkungen auf Datenmodell und langfristige Wartbarkeit (CLAUDE.md §13).

---

## 1. Entscheidungen dieses Entwurfs (zur Prüfung)

1. **Zeitplan-Epochen statt Version-für-Version-Neuberechnung.** Aufeinanderfolgende Versionen mit
   identischem `(intervall, anker)` bilden eine zusammenhängende „Epoche"; die Terminfolge wird
   einmal durchgehend für die Epoche berechnet, nicht pro Version neu gestartet. Nur so bleibt eine
   reine Inhaltsänderung (Betrag) tatsächlich ohne Wirkung auf die Fälligkeitsdaten (K3) – eine
   naive Pro-Version-Neuberechnung ab `wirksamAb` der Inhaltsversion würde denselben stillen
   Anker-Fehler reproduzieren, den K3 gerade ausschließen soll. Details: Abschnitt 3.1,
   „Fälligkeitsberechnung".
2. **Eine Änderungsoperation mit optionalem Zeitplan-Parameter statt zwei separater Methoden.**
   `WiederholungsRegelAenderung.aendern(...)` nimmt immer eine vollständige neue Vorlage entgegen;
   ein optionaler `neuerZeitplan`-Parameter ist `nil` für „nur Inhalt ändern" (Zeitplan wird intern
   unverändert von der Vorgängerversion übernommen – der Aufrufer kann ihn gar nicht versehentlich
   verändern) oder gesetzt für eine ausdrückliche Zeitplanänderung. Das erzwingt K3s Unterscheidung
   strukturell im Typsystem statt durch Aufrufer-Disziplin.
3. **`istAusnahme` liegt auf `WiederholungsVorkommnis`, nicht auf `Ausgabe`.** `Ausgabe` bleibt wie
   in P1b dokumentiert ohne Rückbezug auf ADR-005-Typen. Das Bearbeiten einer Instanz läuft über die
   neue, eng zugeschnittene Operation `WiederholungsAusnahmeBearbeitung` (Ausgabe-Update +
   Ausnahme-Markierung atomar), nicht über eine Erweiterung von `AusgabeErfassung`.
4. **Pausen wirken dauerhaft historisch, erzeugen aber keine Vorkommnis-Zeilen.** Ein Termin
   innerhalb `[von, bis]` einer *beliebigen* – auch längst beendeten – Pause wird nie erzeugt, auch
   nicht nach dem Fortsetzen. Kein materialisierter `uebersprungen`-Eintrag pro Pausentag (dieselbe
   Begründung wie K2 gegen tausende Datensätze bei einer lange zurückliegenden Regel). Explizites
   Überspringen (F-15, ein einzelner Termin) bleibt davon unabhängig und erzeugt weiterhin genau
   einen `WiederholungsVorkommnis`-Eintrag mit Status `uebersprungen`.
5. **`erzeugungAb` ist nach Anlage der Serie unveränderlich.** F-16 beschreibt die Entscheidung
   ausdrücklich nur für die Anlage mit vergangenem Startdatum; eine spätere „doch noch nacherzeugen"-
   Funktion ist keine der F-11–F-16-Anforderungen und bleibt Folgearbeit (Abschnitt 4).
6. **Kündigung (`beendetAm`) ist einmalig, keine Reaktivierung in P7.** Analog zu 5 deckt F-15 nur
   das Setzen ab; ein „Kündigung zurücknehmen" ist keine P7-Anforderung.
7. **Ein vollständiger Erzeugungslauf ist eine einzige Transaktion über alle betroffenen Serien,
   nicht pro Serie atomar (Korrektur gegenüber Version 1.0).** `WiederholungsErzeugung
   .vollstaendigenLaufDurchfuehren(heute:)` liest Serien, Versionen, Pausen und vorhandene
   Vorkommnisse **aller** Serien, berechnet je Serie fehlende Termine und schreibt **alle** daraus
   entstehenden `Ausgabe`-/`WiederholungsVorkommnis`-Zeilen **aller** Serien gemeinsam in genau
   einem `sichernMitRollback()`. Ein Fehler an beliebiger Stelle hinterlässt keinen Teilbestand für
   irgendeine Serie dieses Laufs und führt nicht dazu, dass andere Serien trotzdem fertig verarbeitet
   werden – der gesamte Lauf gewinnt oder verliert gemeinsam. Das liest ADR-005 §4.5 („in genau
   einem Speichervorgang") wörtlich statt, wie in Version 1.0 dieses Entwurfs, als „ein
   Speichervorgang je Serie" – Letzteres war eine unzulässige Verengung.
8. **Ein dedizierter, P7-eigener Actor mit expliziter, nicht reentrant wirkender Laufsperre
   serialisiert den vollständigen Erzeugungslauf (korrigierte Fassung, Version 1.2).**
   `WiederholungsErzeugungsLauf` ist ein `actor` und die einzige Instanz je Prozess, über die
   **jeder** Auslöser (Abschnitt 3.3) sowie `WiederholungsRegelverwaltung` (Abschnitt 3.1) laufen.
   **Bloße Aktor-Isolation reicht dafür nicht aus und ist in Version 1.1 dieses Entwurfs fälschlich
   als ausreichend beschrieben worden:** Swift-Actors sind an jedem `await` innerhalb einer
   isolierten Methode reentrant. Ruft `durchfuehren(heute:)` mit `await` in
   `erzeugung.vollstaendigenLaufDurchfuehren(...)` hinein, kann während genau dieser Unterbrechung
   ein zweiter, gleichzeitiger Aufruf von `durchfuehren(heute:)` denselben Aktor betreten und
   ebenfalls einen eigenständigen vollständigen Lauf beginnen – exakt die Duplizierung, die ADR-005
   §4.5/K9 ausschließt. Ein reines `await erzeugung.vollstaendigenLaufDurchfuehren(...)` ohne
   weiteren Schutz ist damit **keine** Laufsperre, sondern nur eine FIFO-Warteschlange für den
   *Eintritt* in die Methode, nicht für deren *Ausführung*.

   Die korrigierte Sperrsemantik verwaltet stattdessen eine laufende Task explizit als Aktor-Zustand:

   ```swift
   actor WiederholungsErzeugungsLauf {
       private let erzeugung: any WiederholungsErzeugung
       private var laufenderTask: Task<WiederholungsErzeugungsErgebnis, Error>?

       init(erzeugung: any WiederholungsErzeugung) {
           self.erzeugung = erzeugung
       }

       func durchfuehren(heute: Kalendertag) async throws -> WiederholungsErzeugungsErgebnis {
           if let laufenderTask {
               return try await laufenderTask.value
           }
           let neuerTask = Task {
               try await erzeugung.vollstaendigenLaufDurchfuehren(heute: heute)
           }
           laufenderTask = neuerTask
           defer { laufenderTask = nil }
           return try await neuerTask.value
       }
   }
   ```

   Die entscheidende Eigenschaft: Die Prüfung `if let laufenderTask` und die anschließende
   Registrierung `laufenderTask = neuerTask` liegen **ohne dazwischenliegenden Suspendierungspunkt**
   in derselben synchronen Aktor-Ausführung – `Task { ... }` selbst suspendiert nicht, die Zuweisung
   erfolgt unmittelbar danach. Kein zweiter, gleichzeitiger Aufruf kann deshalb zwischen Prüfung und
   Registrierung eintreten (dieselbe Art Zusicherung wie bei `ErsteinrichtungAbschluss`s
   „Prüfung und Schreiben in einer Operation, nicht in zwei getrennten" aus `repository-vertraege.md`
   – hier auf den Start einer Task statt auf `sichernMitRollback()` angewendet). Ein Aufruf, der
   `laufenderTask != nil` vorfindet, hängt sich stattdessen an dieselbe bereits laufende Task und
   erhält deren Ergebnis (oder Fehler) – ein während dieses `await laufenderTask.value` eintreffender
   dritter Aufruf sieht denselben, weiterhin gesetzten `laufenderTask` und hängt sich ebenso an;
   nirgends entsteht dabei eine zweite, tatsächlich parallel ausgeführte Task. `defer { laufenderTask
   = nil }` läuft synchron beim Verlassen der Methode (Erfolg wie Fehlschlag) und setzt die Sperre
   zurück, bevor die Methode tatsächlich zurückkehrt – ein danach eintreffender Aufruf startet einen
   neuen, unabhängigen Lauf.

   Die Aktor-Isolation von `SwiftDataSpeicher` bleibt Teil der Umsetzung (sie serialisiert den
   eigentlichen Schreibzugriff und macht Invariante 13 möglich), ersetzt diese Sperre weiterhin nicht:
   Sie ist eine Persistenz-Implementierungseigenschaft, keine vom Domänenprotokoll erzwungene
   Garantie. Genau eine `WiederholungsErzeugungsLauf`-Instanz je Prozess bleibt architektonische
   Voraussetzung – `laufenderTask` ist Zustand dieser einen Instanz; zwei unabhängig erzeugte
   Instanzen hätten je ihr eigenes `laufenderTask` und würden nicht gegeneinander serialisieren; das
   ist beim Opus-Review gezielt zu prüfen.
9. **Keine `loeschen(...)`-Methode auf den vier neuen Repositories.** F-11–F-16 kennen kein
   Entfernen einer Serie/Version/eines Vorkommnisses/einer Pause, nur Kündigung/Pause als fachliche
   Zustandsänderung. Eine Löschmethode wäre spekulative Komplexität (CLAUDE.md §6).
10. **App-Lifecycle-Anstöße sind Bestandteil von P7, nicht von P8 (Korrektur gegenüber Version
    1.0).** ADR-005 §4.5 nennt App-Start, Wechsel in den Vordergrund, Datumswechsel während der
    Laufzeit, nach einer Regeländerung und manuelle Auslösung ausdrücklich als Auslöser der
    Erzeugung – das ist P7-Fachfunktion, keine P8-Oberflächenfrage. P7 liefert dafür eine **schmale
    App-Integration ohne jede Regelverwaltungs-UI** (Abschnitt 3.3): Es entstehen keine Bildschirme
    zum Anlegen/Ändern/Pausieren/Kündigen von Regeln (das bleibt P8), aber die automatischen
    Auslöser laufen bereits vollständig funktionsfähig im Hintergrund, sobald P7 abgeschlossen ist.
11. **Jeder Auslöser führt denselben vollständigen Lauf aus, keinen auf die Ursache zugeschnittenen
    Teillauf.** App-Start, Vordergrund-Wechsel, Datumswechsel, „nach Regeländerung" und manuelle
    Auslösung rufen alle exakt dieselbe Operation auf einer gemeinsamen `WiederholungsErzeugungsLauf`-
    Instanz auf. Ein nach Ursache differenzierter Teillauf (z. B. „nur die soeben geänderte Serie")
    wäre zusätzliche Komplexität ohne belastbaren Nutzen: Die Operation ist idempotent, und die zu
    erwartende Serienzahl einer Ein-Personen-App liegt weit unter jeder relevanten
    Performance-Schwelle (vgl. K14-Referenzbestand).
12. **Testbares Auslösen ohne Regelverwaltungs-UI über einen Umgebungsvariablen-Seed, analog
    `UI_TESTS_IMPORT_DATEI_PFAD`.** Da P7 keine Oberfläche zum Anlegen einer Serie liefert, kann ein
    XCUITest für den App-Start-Auslöser keine Testregel über die UI erzeugen. `UI_TESTS_
    WIEDERHOLUNG_FAELLIGE_SERIE=1` seedet beim Start (nur im ohnehin testexklusiven
    In-Memory-Speicher) eine feste, rückdatierte Beispielserie direkt über die Repository-Schicht,
    bevor der reguläre App-Start-Auslöser läuft – dasselbe Muster wie die bestehende
    `UI_TESTS_IMPORT_DATEI_PFAD`-Umgehung des Systemdateidialogs (`docs/testing/README.md`, P6).

---

## 2. Ziel

- Fachdomäne und Persistenz für wiederkehrende Ausgaben vollständig gemäß F-11 bis F-16: Serien,
  versionierte Regeln, materialisierte Vorkommnisse, Erzeugung bis einschließlich heute, Ausnahmen,
  Pausen, Kündigung, Vorschau künftiger (noch nicht erzeugter) Termine.
- Monats-/Jahresanker-Grenzfälle (29./30./31., Schaltjahr) korrekt über Regelversionswechsel hinweg.
- Erzeugung ist idempotent, wiederholbar und ohne Duplikate auch bei Absturz mittendrin – über
  beliebig viele Serien eines Laufs hinweg (Entscheidung 7).
- Die Erzeugung läuft automatisch bei App-Start, Wechsel in den Vordergrund, Datumswechsel während
  der Laufzeit, nach jeder Regeländerung und bei manueller Auslösung (ADR-005 §4.5, Entscheidung 10)
  – bereits ab P7, ohne auf die P8-Oberfläche zu warten.

## 3. Scope

### 3.1 Domäne (`AusgabenDomain`)

Neuer Ordner `Sources/AusgabenDomain/Wiederholung/`.

**Entitäten** (alle `Equatable, Hashable, Sendable, Codable`, Muster wie bestehende Entitäten:
validierender öffentlicher Init + nicht validierender `geprueft`-Init für Bestandsdaten/Decoder,
`EntitaetMitMetadaten`-Konformität):

- `WiederholungsSerie`: `metadaten: EntitaetsMetadaten`, `name: String?` (optionaler
  Anzeigename, Kapitel 5 „Name/Anzeige"), `erzeugungAb: Kalendertag` (K2), `beendetAm: Kalendertag?`
  (`nil` = aktiv, ADR-005 §4.4).
- `WiederholungsRegelVersion`: `metadaten`, `serieID: UUID`, `wirksamAb: Kalendertag`,
  `wirksamBis: Kalendertag?` (`nil` = aktuell offene Version), `intervall: Wiederholungsintervall`
  (bestehender P1a-Typ), `anker: Terminanker?` (bestehender P1a-Typ, `nil` nur bei `.tage`),
  `vorlage: WiederholungsVorlage`. Validiert `wirksamBis == nil || wirksamBis >= wirksamAb`, sonst
  `WiederholungsRegelVersionFehler.zeitraumUngueltig`.
- `WiederholungsVorlage` (reiner Wertetyp, kein `EntitaetsMetadaten`): `betrag: Geldbetrag`,
  `kategorieID: UUID`, `unterkategorieID: UUID?`, `haendlerID: UUID?`, `zahlungsquelleID: UUID?`,
  `notiz: String?` – exakt die Felder aus F-13 „Kategorie, optionale Unterkategorie, Händler,
  Zahlungsquelle, Notiz und Standardbetrag".
- `WiederholungsVorkommnisStatus`: `.erzeugt`, `.uebersprungen`.
- `WiederholungsVorkommnis`: `metadaten`, `serieID: UUID`, `faelligkeitsdatum: Kalendertag`,
  `status: WiederholungsVorkommnisStatus`, `erzeugendeVersionID: UUID` (Nachweis, **nicht** Teil des
  Eindeutigkeitsschlüssels, ADR-005 §4.1/K1), `ausgabeID: UUID?`, `istAusnahme: Bool` (Vorgabewert
  `false`, F-14). Validiert `(status == .erzeugt) == (ausgabeID != nil)`, sonst
  `WiederholungsVorkommnisFehler.ausgabeBezugInkonsistent`.
- `Wiederholungspause`: `metadaten`, `serieID: UUID`, `von: Kalendertag`, `bis: Kalendertag?`
  (`nil` = offen/andauernd, ADR-005 §4.4). Validiert `bis == nil || bis >= von`, sonst
  `WiederholungspauseFehler.zeitraumUngueltig`. `fortgesetzt(ab:)`-Wither-Methode setzt
  `bis = ab.plus(tage: -1)` (Pause deckt bis einschließlich des Vortags der Fortsetzung; `plus`
  akzeptiert bereits negative Werte, siehe `Kalendertag.plus(tage:)`).

**`Terminanker.abgeleitet(aus:einheit:)`** (Erweiterung von `Wiederholungsintervall.swift` oder
neue Datei in `Wiederholung/`): leitet den Anker aus einem Datum ab (`.wochentag` aus
`datum.wochentag()`, `.tagImMonat` aus `datum.tag`, `.monatUndTag` aus `datum.monat`/`datum.tag`,
`nil` bei `.tage`) – ADR-005 §4.3 „Beim Anlegen der Serie wird der Anker aus dem Startdatum
abgeleitet."

**Fälligkeitsberechnung je Serie** (reine, persistenzfreie Kernlogik – das Herzstück von P7; bleibt
eine Pro-Serie-Berechnung, auch wenn der Schreibvorgang darüber jetzt laut Entscheidung 7 über
mehrere Serien hinweg atomar ist):

```swift
enum WiederholungsFaelligkeitsberechnung {
    struct FaelligerTermin {
        let datum: Kalendertag
        let inhaltsVersion: WiederholungsRegelVersion   // liefert Vorlage für die Ausgabe
    }

    /// Liefert alle fachlich fälligen Termine im Bereich `[serie.erzeugungAb, bis]`, die weder
    /// bereits einen Vorkommnis-Eintrag (`bereitsVorhanden`, gleich welchen Status) besitzen noch
    /// von einer Pause abgedeckt sind. `versionen` muss lückenlos, überlappungsfrei und nach
    /// `wirksamAb` aufsteigend sortiert sein (Zusicherung des Aufrufers/der Repository-Schicht).
    static func faelligeTermine(
        serie: WiederholungsSerie,
        versionen: [WiederholungsRegelVersion],
        pausen: [Wiederholungspause],
        bereitsVorhanden: Set<Kalendertag>,
        bis: Kalendertag
    ) -> [FaelligerTermin]
}
```

Algorithmus: `versionen` wird in **Zeitplan-Epochen** partitioniert (fortlaufende Versionen mit
identischem `(intervall, anker)`; ein Wechsel eines der beiden Werte beginnt eine neue Epoche). Je
Epoche: `start = max(epoche.wirksamAb, serie.erzeugungAb)`,
`ende = min(epoche.wirksamBis ?? bis, (serie.beendetAm?.plus(tage: -1)) ?? bis, bis)`. Ist
`start > ende`, liefert die Epoche keine Termine. Sonst: `kandidat = intervall.ersterTermin(aufOderNach: start, anker: anker)`, danach solange `kandidat <= ende` wiederholen: Liegt `kandidat`
innerhalb `[pause.von, pause.bis]` einer beliebigen Pause der Serie (bei offener Pause, `bis == nil`,
gilt jedes `kandidat >= pause.von` als abgedeckt), wird er übersprungen, ohne einen Termin zu
liefern. Andernfalls, sofern `kandidat` nicht bereits in `bereitsVorhanden` enthalten ist, wird er
unter der zu `kandidat` inhaltlich zuständigen Version (die Version aus `versionen`, deren
`[wirksamAb, wirksamBis]` `kandidat` enthält) als `FaelligerTermin` geliefert. In jedem Fall
anschließend `kandidat = intervall.naechsterTermin(nach: kandidat, anker: anker)`.

Diese eine Funktion deckt sowohl die reale Erzeugung (`bis = heute`) als auch die Vorschau
(`bis = ein Horizont in der Zukunft`, Ergebnis nachträglich auf `datum > heute` gefiltert) ab –
`WiederholungsVorschau.kommendeTermine(...)` ist ein dünner Aufrufer ohne eigene Terminlogik.

**Repository-Protokolle** (Muster wie bestehende fünf Protokolle, keine `loeschen`-Methode,
Entscheidung 9):

- `WiederholungsSerieRepository`: `finden(id:)`, `speichern(_:heute:)`, `alle() -> [WiederholungsSerie]`.
- `WiederholungsRegelVersionRepository`: `finden(id:)`, `speichern(_:heute:)`,
  `versionen(serieID:) -> [WiederholungsRegelVersion]` (aufsteigend nach `wirksamAb`, Vertrag wie
  `AusgabenSortierung`s stabiler Tie-Break dokumentiert – hier ohne Gleichstandsfall, da
  `wirksamAb` je Serie eindeutig sein muss).
- `WiederholungsVorkommnisRepository`: `finden(id:)`, `speichern(_:heute:)` (prüft **vor** jeder
  Kontextmutation die K1-Eindeutigkeit `(serieID, faelligkeitsdatum)` bei Neuanlage, sonst
  `WiederholungsVorkommnisFehler.terminBereitsVorhanden` – exakt das Muster von
  `UnterkategorieSpeichernFehler.nameBereitsVergeben`), `vorkommnisse(serieID:) -> [WiederholungsVorkommnis]`.
- `WiederholungspauseRepository`: `finden(id:)`, `speichern(_:heute:)`,
  `pausen(serieID:) -> [Wiederholungspause]`.

**Atomare Mehr-Entitäten-Operationen** (eng zugeschnitten, kein generisches `inTransaktion {...}` –
Begründung wie `ErsteinrichtungAbschluss`/`AusgabeErfassung`/`ImportSchreiber` in
`repository-vertraege.md`):

```swift
protocol WiederholungsRegelAnlage: Sendable {
    /// Legt Serie und erste Version gemeinsam an. `nacherzeugungsWahl` ist zwingend, sobald
    /// `startdatum < heute` (F-16); wird sie in diesem Fall nicht übergeben, wirft die Operation
    /// `WiederholungsRegelAnlageFehler.nacherzeugungswahlErforderlich`, **bevor** irgendetwas
    /// gespeichert wird.
    func anlegen(
        name: String?,
        startdatum: Kalendertag,
        intervall: Wiederholungsintervall,
        anker: Terminanker?,               // nil → aus startdatum abgeleitet
        vorlage: WiederholungsVorlage,
        nacherzeugungsWahl: NacherzeugungsWahl?,
        heute: Kalendertag
    ) async throws -> (serie: WiederholungsSerie, version: WiederholungsRegelVersion)
}

enum NacherzeugungsWahl: Sendable {
    case nurAbHeute
    case vergangeneTermineNacherzeugen
}

protocol WiederholungsRegelAenderung: Sendable {
    /// Schließt die aktuell offene Version am Vortag von `stichtag` und legt eine neue offene
    /// Version ab `stichtag` an. `neuerZeitplan == nil` (Inhaltsänderung, K3): die neue Version
    /// übernimmt `intervall`/`anker` unverändert von der Vorgängerversion. `neuerZeitplan != nil`
    /// (Zeitplanänderung, ADR-005 §4.3.1): die neue Version beschreibt den Zeitplan vollständig aus
    /// sich heraus, unabhängig von der Vorgängerkadenz. Die geschlossene Vorgängerversion erhält
    /// `wirksamBis = stichtag.plus(tage: -1)`.
    func aendern(
        serieID: UUID,
        stichtag: Kalendertag,
        neueVorlage: WiederholungsVorlage,
        neuerZeitplan: (intervall: Wiederholungsintervall, anker: Terminanker?)?,
        heute: Kalendertag
    ) async throws -> (geschlossen: WiederholungsRegelVersion, neu: WiederholungsRegelVersion)
}

/// Ergebnis eines vollständigen Erzeugungslaufs, je Serie nur enthalten, wenn mindestens eine
/// neue Ausgabe entstanden ist (spärliches Dictionary).
struct WiederholungsErzeugungsErgebnis: Sendable {
    let neueAusgabenJeSerie: [UUID: [Ausgabe]]
}

protocol WiederholungsErzeugung: Sendable {
    /// Führt einen vollständigen Erzeugungslauf über **alle** Serien aus (Entscheidungen 7/11):
    /// liest Serien, Versionen, Pausen und vorhandene Vorkommnisse aller Serien, berechnet je
    /// Serie fehlende Termine bis `heute` (`WiederholungsFaelligkeitsberechnung`) und schreibt alle
    /// daraus entstehenden `Ausgabe`-/`WiederholungsVorkommnis`-Paare aller Serien gemeinsam in
    /// **einem** Speichervorgang. Lesen, Berechnen und Schreiben liegen ohne Unterbrechungspunkt in
    /// derselben aktor-isolierten Operation. Ein Fehler an beliebiger Stelle hinterlässt keinen
    /// Teilbestand für irgendeine Serie (Invariante 13). Serien ohne fällige Termine tragen nichts
    /// zum Ergebnis bei – kein Fehlerfall.
    ///
    /// Wird ausschließlich über `WiederholungsErzeugungsLauf` aufgerufen, nie direkt (Entscheidung
    /// 8) – die Laufsperre liegt dort, nicht in dieser Implementierung.
    func vollstaendigenLaufDurchfuehren(heute: Kalendertag) async throws -> WiederholungsErzeugungsErgebnis
}

protocol WiederholungsAusnahmeBearbeitung: Sendable {
    /// Aktualisiert eine erzeugte Ausgabe und markiert das zugehörige Vorkommnis atomar als
    /// Ausnahme (F-14). Wirft einen Vertragsfehler, wenn `vorkommnis.ausgabeID != ausgabe.metadaten.id`.
    func bearbeiten(
        ausgabe: Ausgabe,
        vorkommnisID: UUID,
        heute: Kalendertag
    ) async throws -> (ausgabe: Ausgabe, vorkommnis: WiederholungsVorkommnis)
}
```

**Laufsperre (Entscheidung 8) – dedizierter Actor mit expliziter, nicht reentrant wirkender
Sperrsemantik, kein zustandsloser Orchestrator und keine bloße Aktor-Isolation:**

```swift
/// Die alleinige, app-weite Laufsperre aus ADR-005 §4.5/K9 (Entscheidung 8). Genau eine Instanz je
/// Prozess wird sowohl von der schmalen App-Integration (Abschnitt 3.3) als auch von
/// `WiederholungsRegelverwaltung` verwendet – ansonsten wäre die Serialisierung wirkungslos.
///
/// Bloße Aktor-Isolation genügt hier NICHT: Ein Actor ist an jedem `await` innerhalb einer
/// isolierten Methode reentrant. Ein direktes `try await erzeugung.vollstaendigenLaufDurchfuehren
/// (heute:)` als Methodenrumpf würde einem zweiten, gleichzeitigen Aufruf erlauben, genau während
/// dieser Unterbrechung ebenfalls einzutreten und einen eigenständigen zweiten Lauf zu starten.
/// `laufenderTask` macht die Sperre stattdessen explizit.
actor WiederholungsErzeugungsLauf {
    private let erzeugung: any WiederholungsErzeugung
    private var laufenderTask: Task<WiederholungsErzeugungsErgebnis, Error>?

    init(erzeugung: any WiederholungsErzeugung) {
        self.erzeugung = erzeugung
    }

    /// Prüfung (`laufenderTask`) und Registrierung einer neu gestarteten Task liegen ohne
    /// dazwischenliegenden Suspendierungspunkt in derselben synchronen Aktor-Ausführung – kein
    /// zweiter Aufruf kann dazwischentreten. Ein Aufruf, der bereits eine laufende Task vorfindet,
    /// hängt sich an deren Ergebnis an, statt eine eigene zu starten (Invariante 15).
    func durchfuehren(heute: Kalendertag) async throws -> WiederholungsErzeugungsErgebnis {
        if let laufenderTask {
            return try await laufenderTask.value
        }
        let neuerTask = Task {
            try await erzeugung.vollstaendigenLaufDurchfuehren(heute: heute)
        }
        laufenderTask = neuerTask
        defer { laufenderTask = nil }
        return try await neuerTask.value
    }
}
```

**`WiederholungsRegelverwaltung`** (Domänen-Komposition, kein SwiftData-Bezug; setzt den
„nach Regeländerung"-Auslöser aus ADR-005 §4.5 bereits ohne jede P8-Oberfläche testbar um):

```swift
struct WiederholungsRegelverwaltung: Sendable {
    let anlage: any WiederholungsRegelAnlage
    let aenderung: any WiederholungsRegelAenderung
    let lauf: WiederholungsErzeugungsLauf

    /// Legt eine Serie an und führt danach denselben vollständigen Lauf aus wie jeder andere
    /// Auslöser (Entscheidung 11) – über dieselbe geteilte `lauf`-Instanz, also gegen dieselbe
    /// Laufsperre serialisiert wie App-Start/Vordergrund/Datumswechsel.
    func serieAnlegen(..., heute: Kalendertag) async throws
        -> (serie: WiederholungsSerie, version: WiederholungsRegelVersion, neueAusgaben: [Ausgabe])

    /// Analog für eine Regeländerung ab Stichtag.
    func regelAendern(..., heute: Kalendertag) async throws
        -> (geschlossen: WiederholungsRegelVersion, neu: WiederholungsRegelVersion, neueAusgaben: [Ausgabe])
}
```

Beide Methoden filtern `ergebnis.neueAusgabenJeSerie[serie.metadaten.id] ?? []` aus dem
vollständigen Laufergebnis, statt eine eigene, engere Erzeugung nur für die betroffene Serie
anzustoßen (Entscheidung 11).

**Skip-Vorschau-Termin** (F-15 „übersprungen"): keine eigene atomare Operation nötig – ein Aufrufer
konstruiert einen `WiederholungsVorkommnis(status: .uebersprungen, ausgabeID: nil, ...)` und ruft
`WiederholungsVorkommnisRepository.speichern(_:heute:)`; die K1-Eindeutigkeitsprüfung dort verhindert
sowohl das doppelte Überspringen desselben Datums als auch einen Konflikt mit einem zwischenzeitlich
bereits erzeugten Termin.

### 3.2 Persistenz (`AusgabenPersistenz`)

- `SchemaV5` (rein additiv zu `SchemaV4`): vier neue `@Model`-Klassen `SDWiederholungsSerie`,
  `SDWiederholungsRegelVersion`, `SDWiederholungsVorkommnis`, `SDWiederholungspause` – flache
  `UUID`-Fremdschlüssel, keine `@Relationship`, jedes Attribut mit CloudKit-tauglichem Vorgabewert
  (ADR-004 §4). `intervall`/`anker` werden als flache Attribute abgebildet (`intervallEinheit: String`,
  `intervallVielfaches: Int`, `ankerTyp: String?`, `ankerWochentag: Int?`, `ankerTagImMonat: Int?`,
  `ankerMonat: Int?`) statt als kodierter Blob – konsistent mit der bestehenden
  „flache Attribute statt eingebetteter Wertetypen"-Linie (`Aenderungskennung` in
  `persistenz-schema.md`). Migration `SchemaV4` → `SchemaV5`: `.lightweight` (vier neue, leere
  Tabellen, keine Datenwert-Transformation an bestehenden Zeilen).
- Vier neue Mapping-Dateien nach bestehendem Muster (`domaene(_:)`, `schreibeFachfelder(_:_:)`).
- `SwiftDataSpeicher` implementiert die vier neuen Repository-Protokolle sowie
  `WiederholungsRegelAnlage`, `WiederholungsRegelAenderung`, `WiederholungsAusnahmeBearbeitung`
  (jeweils wie gehabt: fachliche Vorbedingungen vor jeder Kontextmutation, Metadaten über
  `metadatenFuerSchreiben(...)`, genau ein `sichernMitRollback()`) sowie neu `WiederholungsErzeugung
  .vollstaendigenLaufDurchfuehren(heute:)`: lädt `alle()` Serien und je Serie ihre Versionen/Pausen/
  Vorkommnisse, berechnet je Serie über `WiederholungsFaelligkeitsberechnung.faelligeTermine(...)`
  die fehlenden Termine, bereitet **alle** daraus entstehenden `SDAusgabe`-/`SDWiederholungsVorkommnis`-
  Zeilen aller Serien im selben `ModelContext` vor und ruft danach **ein einziges**
  `sichernMitRollback()` für den gesamten Lauf (Entscheidung 7, Invariante 13).
- Neuer, dauerhaft eingecheckter `SchemaV4`-Fixture-Store (ADR-003 §6 „jeder Fixture-Stand"),
  migriert nach `SchemaV5` und anhand von Datenwerten geprüft (die vier neuen Tabellen leer, aber
  lesbar; bestehende sechs Tabellen unverändert).

### 3.3 Schmale App-Integration (`Ausgaben`-App-Target, Entscheidung 10)

Kein neuer Bildschirm, keine Regelverwaltungs-UI – ausschließlich die Verdrahtung der in ADR-005
§4.5 genannten Auslöser mit der bereits vollständig in `AusgabenDomain`/`AusgabenPersistenz`
getesteten Erzeugung:

- **Eine einzige, app-weite `WiederholungsErzeugungsLauf`-Instanz**, angelegt an derselben Stelle
  wie der produktive `SwiftDataSpeicher` (`AusgabenApp`), injiziert sowohl in
  `WiederholungsErzeugungsAusloeser` unten als auch in `WiederholungsRegelverwaltung` – bereits ab
  P7, nicht erst „sobald P8 existiert": `WiederholungsRegelverwaltung` ist P7-Scope (Abschnitt 3.1)
  und wird dort bereits gegen dieselbe Instanz getestet, auch wenn ihr in P7 noch keine Oberfläche
  vorgeschaltet ist. Das ist keine bloße Bequemlichkeit, sondern zwingend: `laufenderTask`
  (Entscheidung 8) ist Zustand genau dieser einen Instanz – zwei unabhängig konstruierte Instanzen
  hätten je ihr eigenes `laufenderTask` und würden zwei gleichzeitige vollständige Läufe nicht
  verhindern.
- `Ausgaben/Wiederholung/WiederholungsErzeugungsAusloeser.swift`, `@MainActor`, hält die geteilte
  `WiederholungsErzeugungsLauf`-Instanz und die injizierte `Uhr` (K13), drei dünne
  Weiterleitungsmethoden `beiStart()`, `beiVordergrund()`, `beiDatumswechsel()` – jede ruft
  ausschließlich `try? await lauf.durchfuehren(heute: uhr.heute())` auf. Ein Fehlschlag wird als
  begrenztes lokales Diagnoseprotokoll festgehalten (NFR „Logging" – keine Beträge/Namen/Notizen),
  blockiert aber nie den App-Start oder eine Bedienung: Ein automatischer Auslöser darf laut NFR
  „Offline"/„Zuverlässigkeit" keine Kernaktion verzögern; der nächste Auslöser (spätestens der
  nächste App-Start) holt eine fehlgeschlagene Erzeugung idempotent nach.
- Verdrahtung in `AusgabenApp`: `beiStart()` beim Start (an derselben Stelle wie die bestehende
  `AusgabenApp.initialisieren()`-Prüfung); `.onChange(of: scenePhase)` ruft `beiVordergrund()` bei
  Wechsel zu `.active` (ein redundanter zusätzlicher Aufruf unmittelbar nach `beiStart()` beim
  allerersten Start ist harmlos, da die Operation idempotent ist – kein eigener Schutz dagegen
  nötig); Registrierung auf `NSNotification.Name.NSCalendarDayChanged` ruft `beiDatumswechsel()`
  (Datumswechsel während der Laufzeit).
- „Manuelle Auslösung" (ADR-005 §4.5) braucht in P7 keine eigene UI-Komponente – der
  Einstiegspunkt (`WiederholungsErzeugungsLauf.durchfuehren(heute:)`) ist bereits direkt aufrufbar;
  P8 verdrahtet ihn später mit einer sichtbaren Aktion.
- „Nach Regeländerung" (ADR-005 §4.5) ist bereits vollständig über `WiederholungsRegelverwaltung`
  (Abschnitt 3.1) funktionsfähig und getestet, obwohl P7 keine Oberfläche liefert, die sie aufruft –
  P8 ruft später `WiederholungsRegelverwaltung` statt `WiederholungsRegelAnlage`/
  `WiederholungsRegelAenderung` direkt auf.
- Test-Seed-Mechanismus für Ebene 3 (Entscheidung 12): `UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE=1`
  (nur wirksam gemeinsam mit `UI_TESTS_IN_MEMORY_SPEICHER=1`) legt vor `beiStart()` eine feste,
  rückdatierte monatliche Beispielserie direkt über die Repository-Schicht an.

## 4. Nicht-Scope

- P8: die eigentliche Regelverwaltungs-Oberfläche (Bildschirme zum Anlegen/Ändern/Pausieren/
  Kündigen, Vorschau-Ansicht, kritische Bestätigungsdialoge) sowie eine sichtbare Aktion für die
  „manuelle Auslösung". P8 verdrahtet dafür `WiederholungsRegelverwaltung`/
  `WiederholungsErzeugungsLauf` mit UI, verschiebt aber keine P7-Funktion (Entscheidung 10) – die
  automatischen Auslöser aus Abschnitt 3.3 laufen bereits vollständig mit P7.
- P9 (Auswertungen: „wiederkehrend gegenüber unregelmäßig", Filter auf Herkunft in der UI).
- CloudKit/P13, generische geräteübergreifende Transaktionsschnittstelle.
- Zusätzliche Intervallformen jenseits Tage/Wochen/Monate/Jahre (ADR-005 §7, „jeden zweiten
  Dienstag" o. Ä.).
- Spätere Änderung von `erzeugungAb` nach Anlage; Reaktivierung einer gekündigten Serie
  (Entscheidungen 5/6).
- Manuelles Zusammenführen mehrerer Regeln oder nachträgliches Verschieben von Vorkommnissen
  zwischen Serien.

## 5. Datenintegritätsinvarianten (Pflicht)

1. Eindeutigkeitsschlüssel eines Vorkommnisses ist `(serieID, faelligkeitsdatum)` – unabhängig von
   der erzeugenden Version (ADR-005 §4.1/K1). Durchgesetzt von
   `WiederholungsVorkommnisRepository.speichern(_:heute:)` vor jeder Kontextmutation.
2. Termine vor `serie.erzeugungAb` werden nie erzeugt, auch nicht durch einen späteren Lauf (K2).
3. Mehrere – auch überlappende – vollständige Erzeugungsläufe erzeugen zusammen exakt dieselbe
   Termin-/Ausgabenmenge wie ein einzelner Lauf – keine Duplikate, unabhängig von Reihenfolge oder
   Überschneidung (Entscheidungen 7/8, K9).
4. Eine reine Inhaltsänderung (`aendern(..., neuerZeitplan: nil, ...)`) verändert kein einziges
   Fälligkeitsdatum eines künftig zu erzeugenden Termins gegenüber der Vorgängerversion
   (Regressionstest gegen die in K3 beschriebene stille Ankerverschiebung).
5. Eine Zeitplanänderung (`aendern(..., neuerZeitplan: (...), ...)`) berechnet ihre erste Fälligkeit
   ausschließlich aus Intervall und Anker der neuen Version, unabhängig von der Kadenz der
   Vorgängerversion (ADR-005 §4.3.1).
6. Zwei aufeinanderfolgende Versionen derselben Serie überlappen sich nie und lassen keine Lücke:
   `vorgänger.wirksamBis == nachfolger.wirksamAb.plus(tage: -1)`.
7. Bereits materialisierte Vorkommnisse werden durch eine Regeländerung nie neu bewertet oder
   verändert (ADR-005 §4.3.2) – auch dann nicht, wenn ein rückwirkender Stichtag für dasselbe Datum
   fachlich einen anderen Zeitplan vorsähe.
8. Ein Termin innerhalb `[von, bis]` einer beliebigen Pause der Serie – aktiv, bereits beendet oder
   offen – wird nie erzeugt (Entscheidung 4); nach dem Fortsetzen einer Pause werden die zuvor
   pausierten Termine **nicht** rückwirkend erzeugt.
9. Ein Termin auf oder nach `serie.beendetAm` wird nie erzeugt; Termine vor `beendetAm`, die noch
   nicht erzeugt waren (z. B. wegen `erzeugungAb`-Rückstand), werden weiterhin regulär erzeugt
   (Kündigung wirkt nur auf die Zukunft, nie rückwirkend auf ausstehende Vergangenheitstermine).
10. Kündigung und Pause entfernen oder verändern nie eine bereits erzeugte `Ausgabe` oder ihren
    `WiederholungsVorkommnis`-Eintrag.
11. Jede erzeugte `Ausgabe` trägt `herkunft: .wiederkehrend` und ein Datum `<= heute` (durch
    Konstruktion: `WiederholungsFaelligkeitsberechnung` liefert nie ein Datum `> bis`).
12. `WiederholungsRegelAnlage.anlegen(...)` und `WiederholungsRegelAenderung.aendern(...)` sind je
    ein `sichernMitRollback()`-Aufruf über beide betroffenen Entitäten; ein injizierter
    Speicherfehler hinterlässt weder eine neue/geänderte Version noch eine neue Serie noch einen
    fortgeschriebenen `lokalerZaehler` (geprüft über denselben **und** einen frischen
    `SwiftDataSpeicher`, Muster wie `TransaktionsFehlerinjektionTests`).
13. **Ein vollständiger Erzeugungslauf (`WiederholungsErzeugung.vollstaendigenLaufDurchfuehren
    (heute:)`) ist genau ein `sichernMitRollback()`-Aufruf über alle in diesem Lauf neu
    entstehenden `Ausgabe`- und `WiederholungsVorkommnis`-Zeilen aller betroffenen Serien
    gemeinsam** (Entscheidung 7). Ein Fehler an beliebiger Stelle – unabhängig davon, bei welcher
    Serie er auftritt – hinterlässt keinen Teilbestand für irgendeine Serie dieses Laufs und lässt
    keine andere Serie desselben Laufs fertig verarbeitet zurück (Absturz-während-Erzeugung,
    ADR-005 §6).
14. `WiederholungsAusnahmeBearbeitung.bearbeiten(...)` schreibt Ausgabe-Update und
    Ausnahme-Markierung in einem `sichernMitRollback()`; ein Fehlschlag hinterlässt weder eine
    geänderte Ausgabe noch ein als Ausnahme markiertes Vorkommnis.
15. **Zu jedem Zeitpunkt läuft höchstens eine tatsächliche Ausführung von
    `WiederholungsErzeugung.vollstaendigenLaufDurchfuehren(...)` – durchgesetzt durch die explizite
    `laufenderTask`-Sperre in `WiederholungsErzeugungsLauf`, nicht durch bloße Aktor-Isolation**
    (Entscheidung 8): Überlappende Aufrufe von `durchfuehren(heute:)` auf derselben (app-weit
    geteilten) Instanz teilen sich dieselbe laufende Task und deren Ergebnis, statt je eine eigene
    Ausführung zu starten – auch dann, wenn ein weiterer Aufruf genau während des `await` innerhalb
    einer bereits laufenden Ausführung eintrifft (Reentranz-Fall). Erst ein Aufruf, der nach
    vollständigem Abschluss (committed oder fehlgeschlagen) der vorherigen Task eintrifft, startet
    eine neue, unabhängige Ausführung.

## 6. Fehlerfälle (Pflicht)

- Serienanlage mit `startdatum < heute` ohne `nacherzeugungsWahl` →
  `WiederholungsRegelAnlageFehler.nacherzeugungswahlErforderlich`, kein Schreibvorgang.
- Regeländerung mit `stichtag <= aktuelle offene Version.wirksamAb` →
  `WiederholungsRegelAenderungFehler.stichtagNichtNachVersionsbeginn`, kein Schreibvorgang.
- Zwei gleichzeitige Skip- bzw. Erzeugungsversuche für dasselbe `(serieID, faelligkeitsdatum)` →
  genau einer erfolgreich, der andere erhält `WiederholungsVorkommnisFehler.terminBereitsVorhanden`.
- `WiederholungsAusnahmeBearbeitung.bearbeiten(...)` mit inkonsistenter Ausgabe-/Vorkommnis-Zuordnung
  → Vertragsfehler, kein Schreibvorgang.
- Ungültiger Wertebereich in `WiederholungsRegelVersion`/`Wiederholungspause` (`wirksamBis < wirksamAb`
  bzw. `bis < von`) → `zeitraumUngueltig`, keine Persistenz.
- Injizierter Speicherfehler in `WiederholungsRegelAnlage`, `WiederholungsRegelAenderung` oder
  `WiederholungsAusnahmeBearbeitung` → kein Teilzustand (Invarianten 12/14), geprüft über denselben
  und einen frischen `SwiftDataSpeicher`.
- Injizierter Speicherfehler mitten in einem vollständigen Erzeugungslauf mit **mehreren** fälligen
  Serien → alle Serien dieses Laufs bleiben bei null neuen Datensätzen, nicht nur die zuletzt
  verarbeitete (Invariante 13), geprüft über denselben und einen frischen `SwiftDataSpeicher`.
- Zwei (oder mehr) überlappende Aufrufe von `durchfuehren(heute:)` über dieselbe
  `WiederholungsErzeugungsLauf`-Instanz (z. B. App-Start und ein nahezu gleichzeitiger
  Vordergrund-Wechsel), einschließlich des Falls, dass der zweite Aufruf exakt während eines
  `await` innerhalb der bereits laufenden Ausführung eintrifft → beide erhalten das Ergebnis
  derselben, tatsächlich nur einmal ausgeführten `vollstaendigenLaufDurchfuehren(...)`-Aufrufs;
  keine Duplikate, kein widersprüchlicher Zwischenzustand, keine zweite tatsächliche Ausführung
  (Invariante 15).
- Die geteilte, laufende Task schlägt fehl (z. B. injizierter Speicherfehler) → alle wartenden
  Aufrufer erhalten denselben Fehler; ein danach eintreffender Aufruf startet einen neuen,
  unabhängigen Lauf (`laufenderTask` wurde beim Verlassen zurückgesetzt), kein dauerhaft
  „verklemmter" Zustand.
- `vollstaendigenLaufDurchfuehren(...)` ohne jede pausierte, gekündigte oder bereits vollständig
  erzeugte Serie → leeres Ergebnis, kein Fehler.
- Serie mit `startdatum` in der Zukunft → keine `nacherzeugungsWahl` nötig, `erzeugungAb = startdatum`,
  ein Lauf vor diesem Datum liefert für diese Serie kein Ergebnis.

## 7. Pflicht-Tests (Übersicht)

### Ebene 1 – `AusgabenDomainTests/Wiederholung/`

- `WiederholungsFaelligkeitsberechnungTests`: Anker 29./30./31. über 24 Folgemonate innerhalb einer
  Epoche; Schaltjahr Februar; reine Inhaltsänderung ab Stichtag → identische Fälligkeitsdaten
  (Regressionstest gegen K3); Intervallwechsel monatlich → vierteljährlich ab 15. März mit Anker aus
  Stichtag → erste neue Fälligkeit 15. März, danach 15. Juni (ADR-005 §6-Beispiel); Ankerwechsel
  vom 1. auf den 15. mit Stichtag 20. März → erste neue Fälligkeit 15. April (ADR-005 §6-Beispiel);
  Ankerwechsel auf den 31. mit Stichtag im Februar (Monatsende-Regel bleibt gültig); Stichtag fällt
  auf ein bereits materialisiertes Vorkommnis → keine zweite Anlage; rückwirkender Stichtag mit
  bereits erzeugten Terminen → Vergangenheit unverändert; zwei aufeinanderfolgende
  Zeitplanwechsel → keine Überlappung, keine Lücke; Zusammenspiel mit `erzeugungAb` (Untergrenze
  bleibt maßgeblich, auch bei rückwirkendem Stichtag vor der Untergrenze); Termin innerhalb einer
  offenen Pause wird nie geliefert, auch nicht nach Fortsetzen der Pause auf ein späteres Datum, für
  einen erneuten Lauf mit demselben `bis`; Termin exakt auf `beendetAm` ausgeschlossen, Vortag
  eingeschlossen; Wochentag-Anker-Fälle (Stichtag trifft Anker, weicht ab, kein Anker gesetzt).
- `WiederholungsVorschauTests`: liefert ausschließlich Termine `> heute`; ein bereits explizit
  übersprungener künftiger Termin erscheint nicht in der Vorschau; Vorschau einer pausierten/
  gekündigten Serie liefert entsprechend leere/verkürzte Liste.
- `WiederholungsRegelAnlageTests` (gegen Fake-Repositories): `startdatum == heute` benötigt keine
  Wahl; `startdatum < heute` ohne Wahl wirft `nacherzeugungswahlErforderlich`; `.nurAbHeute` setzt
  `erzeugungAb = heute`; `.vergangeneTermineNacherzeugen` setzt `erzeugungAb = startdatum`;
  `startdatum > heute` benötigt keine Wahl und `erzeugungAb = startdatum`; Anker wird korrekt aus
  `startdatum` abgeleitet für jede der vier Einheiten (kein Anker bei `.tage`).
- `WiederholungsRegelAenderungTests`: Inhaltsänderung übernimmt `intervall`/`anker` exakt von der
  Vorgängerversion; Zeitplanänderung ignoriert die Vorgänger-Kadenz vollständig;
  `stichtag <= aktuelle wirksamAb` wird abgelehnt; Vorgängerversion erhält exakt
  `stichtag.plus(tage: -1)` als `wirksamBis`.
- `WiederholungsErzeugungTests` (gegen Fake-Repositories, ein Fake implementiert
  `WiederholungsErzeugung.vollstaendigenLaufDurchfuehren(heute:)` über **mehrere** Fake-Serien
  gleichzeitig): ein Lauf erzeugt für jede fällige Serie alle fehlenden Termine mit korrekt aus der
  jeweils inhaltlich zuständigen Version übernommener Vorlage, unbeteiligte (pausierte/leere)
  Serien tragen nichts zum Ergebnis bei; doppelter/überlappender Lauf erzeugt keine weiteren
  Datensätze; „Nacherzeugung nach vorheriger Ablehnung" (ADR-005 §6) – eine mit `.nurAbHeute`
  angelegte Serie (F-16, `erzeugungAb = heute` bei Anlage) erzeugt bei jedem späteren Lauf mit
  fortschreitendem `heute` ausschließlich Termine ab `erzeugungAb`, nie die zuvor bewusst
  abgelehnten Termine davor (Regressionstest zu Entscheidung 5/Invariante 2, kein eigenständiges
  „doch noch nacherzeugen"-Feature); eine bearbeitete Einzelausnahme gefolgt von einer
  Regeländerung zum selben Stichtag bleibt getrennt (beide Änderungen bestehen unabhängig fort).
- `WiederholungsErzeugungsLaufTests` (Actor-Ebene, Entscheidung 8) – **muss die Überlappung während
  eines echten `await` nachweisen, nicht nur einen Zähler innerhalb einer rein synchronen
  Actor-Methode prüfen**: Ein rein synchroner Fake würde dem Actor nie Gelegenheit geben, tatsächlich
  reentrant zu werden, und würde die in Entscheidung 8 beschriebene Fehlerklasse auch bei einer
  fehlerhaften Implementierung (direktes `try await erzeugung...` ohne `laufenderTask`) nicht
  aufdecken – ein solcher Test bewiese nichts. Der Fake `WiederholungsErzeugung` enthält deshalb
  eine **echte Unterbrechung** in seinem Methodenrumpf (z. B. `try await Task.sleep(for:
  .milliseconds(50))` an Stelle des eigentlichen Speichervorgangs) und zählt seine tatsächlichen
  Aufrufe über einen eigenen, isolierten Zähler (z. B. einen kleinen Test-Actor), der beim Betreten
  prüft/festhält, ob bereits ein anderer Aufruf aktiv ist, bevor die künstliche Verzögerung beginnt.
  Zwei mit `async let` gleichzeitig ausgelöste `durchfuehren(heute:)`-Aufrufe auf **derselben**
  `WiederholungsErzeugungsLauf`-Instanz – der zweite ausdrücklich so getimt, dass er während der
  künstlichen Verzögerung des ersten eintrifft (z. B. über einen kurzen `Task.sleep` vor dem
  zweiten `async let`, oder indem der Fake seinen Eintritt über eine `AsyncStream`/Continuation erst
  signalisiert, sobald er tatsächlich läuft) – belegen: der Fake-Methodenrumpf wird **exakt einmal**
  aufgerufen (nicht zweimal), zu keinem Zeitpunkt sind zwei Aufrufe gleichzeitig aktiv, und beide
  `durchfuehren(heute:)`-Aufrufe liefern dasselbe Ergebnisobjekt/denselben Wert (geteiltes Ergebnis).
  Ein dritter, erst nach vollständigem Abschluss ausgelöster Aufruf löst dagegen eine zweite,
  eigenständige Ausführung des Fake-Methodenrumpfs aus (Aufrufzähler steigt auf `2`) – belegt, dass
  die Sperre nach Abschluss tatsächlich zurückgesetzt wird und nicht dauerhaft blockiert.
- `WiederholungsRegelverwaltungTests`: `serieAnlegen(...)` legt Serie+Version an und liefert exakt
  die im selben, anschließend über dieselbe `WiederholungsErzeugungsLauf`-Instanz ausgelösten Lauf
  neu erzeugten Ausgaben dieser Serie zurück (auch wenn zeitgleich andere Serien existieren);
  `regelAendern(...)` analog.
- `WiederholungsAusnahmeBearbeitungTests`: markiert Vorkommnis korrekt, aktualisiert verknüpfte
  Ausgabe; inkonsistente Zuordnung wird abgelehnt.
- `WiederholungspauseTests`: `fortgesetzt(ab:)` setzt `bis` korrekt; mehrere Pausen im Zeitverlauf
  derselben Serie sind unabhängig darstellbar.
- `WiederholungsVorkommnisTests`/`WiederholungsRegelVersionTests`/`WiederholungspauseTests`
  (Entitäten-Ebene, Muster wie bestehende `Entitaeten/*Tests.swift`): Validierung, `mitMetadaten`,
  Codable-Roundtrip.

### Ebene 2 – `AusgabenPersistenzTests`

- Vier neue `*RepositoryPersistenzTests`: Revisionsvergabe, `WiederholungsVorkommnisRepository`
  zusätzlich die K1-Eindeutigkeitsprüfung gegen einen echten SwiftData-Rundlauf.
- `WiederholungsRegelAnlagePersistenzTests`: Atomarität (Serie + Version in genau einem `save()`),
  Fehlerinjektion (kein Teilzustand, geprüft über denselben und einen frischen `SwiftDataSpeicher`).
- `WiederholungsRegelAenderungPersistenzTests`: Atomarität (Schließen + Neuanlage in genau einem
  `save()`), Fehlerinjektion.
- `WiederholungsErzeugungPersistenzTests`: Ein Lauf über **mehrere gleichzeitig fällige Serien**
  (mindestens drei: eine mit mehreren fälligen Terminen, eine pausierte, eine bereits vollständig
  erzeugte) schreibt alle neuen Zeilen aller Serien in genau einem `save()`
  (`anzahlSpeichernAufrufe == 1`); Fehlerinjektion mitten in einem solchen Mehr-Serien-Lauf
  hinterlässt für **keine** der beteiligten Serien einen Teilbestand, geprüft über denselben und
  einen frischen `SwiftDataSpeicher`; Absturz-während-Erzeugung mit mehreren fälligen Terminen
  derselben Serie.
- `WiederholungsErzeugungsLaufPersistenzTests` (Entscheidung 8, gegen echten `SwiftDataSpeicher` –
  hier ist keine künstliche Verzögerung nötig, da echte SwiftData-I/O bereits reale
  Suspendierungspunkte enthält): zwei mit `async let` gleichzeitig ausgelöste
  `durchfuehren(heute:)`-Aufrufe auf derselben `WiederholungsErzeugungsLauf`-Instanz erzeugen
  zusammen exakt dieselbe Menge wie ein einzelner Aufruf – keine Duplikate, kein doppelt gezählter
  `lokalerZaehler`-Sprung, und `SwiftDataSpeicher.anzahlSpeichernAufrufe == 1` nach beiden
  Aufrufen (belegt, dass tatsächlich nur ein `sichernMitRollback()` ausgeführt wurde, nicht zwei
  separate).
- `WiederholungsAusnahmeBearbeitungPersistenzTests`: Atomarität, Fehlerinjektion.
- `MigrationTests` erweitert um „Migration SchemaV4 -> SchemaV5" gegen einen neuen, dauerhaft
  eingecheckten `SchemaV4`-Fixture-Store: vier neue Tabellen leer, aber lesbar; bestehende sechs
  Tabellen unverändert; ein vollständiger Lauf funktioniert unmittelbar nach der Migration.

### Ebene 3 – `AusgabenUITests`

- `WiederholungErzeugungAppStartUITests` (neu, Entscheidung 12): mit `UI_TESTS_IN_MEMORY_SPEICHER=1`
  **und** `UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE=1` gestartet – die geseedete, rückdatierte
  Beispielserie erzeugt beim App-Start ohne jede manuelle Interaktion sichtbar wiederkehrend
  erzeugte Ausgaben in der Ausgabenliste.
- Vordergrund-Wechsel und Datumswechsel während der Laufzeit bleiben ohne eigenen XCUITest:
  Hintergrund-/Vordergrund-Simulation und simulierter Tageswechsel sind in XCUITest/Simulator
  bekannt unzuverlässig; die fachliche Korrektheit ist durch die Ebene-1/2-Tests von
  `WiederholungsErzeugungsLauf`/`WiederholungsErzeugung` vollständig abgedeckt, die drei- bis
  vierzeiligen Weiterleitungsmethoden `beiVordergrund()`/`beiDatumswechsel()` selbst bleiben –
  analog zu `AusgabenModelContainer.erzeugeProduktiv()` (`persistenz-schema.md`) – bewusst
  ungetestete, minimale Glue-Code.

## 8. Bekannte, bewusst offene Restpunkte (nicht Blocker für P7)

- Spätere Änderung von `erzeugungAb` nach Anlage sowie Reaktivierung einer gekündigten Serie
  (Entscheidungen 5/6) sind keine F-11–F-16-Anforderungen und bleiben zurückgestellt, bis ein
  konkreter Bedarf entsteht.
- Eine spätere, bewusste Sammelaktion, die zuvor per „nur ab heute" übergangene Vergangenheits-
  termine doch noch nacherzeugt (`erzeugungAb` nachträglich absenken), ist in P7 nicht vorgesehen
  (Entscheidung 5) – F-16 verlangt die Entscheidung nur einmalig bei der Anlage. Sollte sich im
  Opus-Review oder bei der P8-Planung zeigen, dass F-16 tatsächlich eine nachträgliche Korrektur
  dieser Entscheidung verlangt, ist das ein `REPLAN_REQUIRED`-würdiger Befund gegen diese Matrix,
  kein stiller Nachtrag.
- Vordergrund-Wechsel-/Datumswechsel-Auslöser ohne eigenen XCUITest (siehe Ebene 3) – bewusste,
  dokumentierte Lücke, kein Versehen.
- Sollte die Serienzahl einer Installation künftig so groß werden, dass ein vollständiger
  Erzeugungslauf über alle Serien (Entscheidung 7) spürbar wird, ist eine ursachenbezogene
  Teillauf-Optimierung (Entscheidung 11 revidieren) denkbar – für die K14-Referenzgrößenordnung
  einer Ein-Personen-App ist das keine P7-Anforderung.
- **(Vollständig behoben in P8) B-4 – Anhängen an eine laufende Task, zwei fachlich verschiedene
  Ausprägungen (Opus-Review-Befund B-4, gezielte Nachbesserung Runde 3).** Ursprünglich in Runde 1
  als P8-Restpunkt dokumentiert, auf ausdrücklichen Wunsch teilweise noch innerhalb von P7 behoben
  – die Nachprüfung der Runde 3 hat dabei präzisiert, dass B-4 zwei unabhängige Ausprägungen
  zusammenfasste, von denen zunächst nur die erste durch die Nachbesserung tatsächlich geschlossen
  wurde. Die zweite (Snapshot-)Ausprägung ist seit P8 (Commits `cda75d9`, `79210f0`,
  `5aec211` – `WiederholungsErzeugungsLauf`s Generationskennung/Kettenspitzen-Modell,
  `docs/reviews/p8-akzeptanzmatrix.md` Abschnitt 3.4 Punkt 1) ebenfalls vollständig behoben; siehe
  „Status seit P8" unten für beide Ausprägungen zusammen.

  - **Datumsbezogene Ausprägung – behoben.** Trifft während eines laufenden Aufrufs mit `heute = A`
    ein weiterer Aufrufer mit `heute = B > A` ein (z. B. ein Datumswechsel während eines laufenden
    Vordergrund-Auslösers), erzwingt `WiederholungsErzeugungsLauf.durchfuehren(heute:)` jetzt
    zuverlässig einen Nachlauf bis mindestens `B`, bevor dieser Aufrufer zurückkehrt – siehe die
    Typdokumentation dort für die vollständige Sperrsemantik. Kein 24-Stunden-Verzögerungsfenster
    mehr für diesen Fall.
  - **Datenstands-/Snapshot-Ausprägung – weiterhin bewusst offen, kein P7-Blocker.** Rufen
    `WiederholungsRegelverwaltung.serieAnlegen(...)`/`regelAendern(...)` `lauf.durchfuehren(heute:)`
    mit **demselben** `heute` auf wie ein zu diesem Zeitpunkt bereits laufender automatischer Lauf
    (der Regelfall, da beide `heute` taggenau aus derselben `Uhr` beziehen), greift weiterhin nur der
    unveränderte Anhäng-Pfad (`heute <= laufendesHeute`). Hat der Laufkörper zu diesem Zeitpunkt
    bereits vollständig gelesen, bevor die soeben committete Serie/Version sichtbar wurde, liefert
    der angehängte Aufruf ein Ergebnis, das diese Serie noch nicht kennt – `neueAusgaben` kann dann
    leer bleiben, obwohl durch die Änderung Termine fällig wurden. **Kein Datenverlust:** Die
    Erzeugung selbst unterbleibt nicht, sie wird lediglich beim nächsten Auslöser (nächster
    automatischer Lauf oder ein erneuter manueller Aufruf) idempotent nachgeholt – nur der
    unmittelbare Rückgabewert dieses einen Aufrufs kann die neue Serie fälschlich nicht ausweisen.
    Folgearbeit für P8: `durchfuehren(heute:)` bzw. `WiederholungsRegelverwaltung` müssten dafür
    einen Datenstand (z. B. einen Schreib-Generationszähler) statt nur `heute` vergleichen, um zu
    erkennen, dass ein zwischenzeitlich committeter Schreibvorgang einen bereits laufenden Lauf mit
    gleichem `heute` überholt hat.

  Als Nebeneffekt dieser Runde ebenfalls vollständig behoben: der zuvor als Opus-Review-Befund R-1
  dokumentierte fehlende Aktualisierungspfad – `AusgabenListeAnsicht` reagiert jetzt auf
  `Notification.Name.wiederholungsErzeugungAbgeschlossen` und lädt nach jedem erfolgreichen
  automatischen Lauf neu, unabhängig davon, ob dieser Lauf blockierend oder entkoppelt lief.
- **(Behoben in P8) R-2 (Opus-Review, Runde 3): `AusgabenListeAnsicht` serialisiert ihre beiden
  `laden()`-Auslöser nicht.** Seit dem Aktualisierungspfad zu B-4/R-1 konnte `laden()` sowohl aus dem
  ursprünglichen `.task` beim Erscheinen als auch aus dem neuen `.onReceive(...)` für
  `wiederholungsErzeugungAbgeschlossen` ausgelöst werden; `laden()` selbst hielt keinen Task-Handle
  und keine Ladegeneration. Zwei zeitlich eng benachbarte Durchläufe konnten ihre Zuweisungen
  (`ausgaben`, `kategorienNachID`, `haendlerNachID`) verschränken – im ungünstigsten Fall gewann der
  ältere Durchlauf zuletzt und verdrängte die gerade sichtbar gewordene neue Ausgabe wieder aus der
  Liste. Kein Datenverlust im Speicher, selbstheilend beim nächsten Laden – trotzdem seit P8
  strukturell geschlossen: siehe „Status seit P8" unten.
- **(Behoben in P8) Ehemals bekannte, nicht blockierende Einschränkung der Nachlauf-Sperre
  (Opus-Review, Runde 3):** `WiederholungsErzeugungsLauf.durchfuehren(heute:)` verhinderte den in
  der ersten Fassung dieser Nachbesserung gefundenen Livelock ursprünglich durch ein gezieltes
  `await Task.yield()` nach dem Abwarten eines nicht ausreichenden laufenden Laufs – das behob die
  Ursache, stützte sich aber auf übliches, sprachlich nicht zugesichertes Verhalten des
  Standard-Actor-Executors statt auf eine strukturelle Garantie. Siehe „Status seit P8" unten.

  Details und die vollständige Nachprüfung in `docs/reviews/p7-review.md`, Runde 3.

### Status seit P8: alle vier P7-Restpunkte geschlossen

Auf ausdrücklichen Benutzerauftrag hat P8 (statt sie wie ursprünglich hier vermerkt zurückzustellen)
alle vier oben dokumentierten Restpunkte bereits vor der eigentlichen P8-UI-Implementierung
verbindlich behoben – Details, Entscheidungen und Pflichttests dazu stehen in
`docs/reviews/p8-akzeptanzmatrix.md` Abschnitt 3.4. Der Opus-Review des gesamten P8-Pakets
(einschließlich dieser vier Punkte) steht noch aus und wird nach Abschluss der P8-UI-Bildschirme in
`docs/reviews/p8-review.md` dokumentiert:

1. **Snapshot-Ausprägung von B-4 (Datenstand statt nur `heute`).** `WiederholungsErzeugungsLauf`
   trägt jetzt eine monoton steigende Segment-/Generationskennung; `generationNachSchreibenErmitteln()`
   liefert nach einem Schreibvorgang die Kennung, die ein danach registriertes Segment mindestens
   tragen wird. `WiederholungsRegelverwaltung.serieAnlegen(...)`/`regelAendern(...)` lesen sie nach
   dem eigenen Schreibvorgang und übergeben sie als `mindestensGeneration` – ein Lauf mit
   identischem `heute`, der bereits vor dem eigenen Commit lief, wird dadurch nie mehr
   wiederverwendet. Commits `cda75d9`, `79210f0`.
2. **Strukturelle Nachlauf-Sperre statt `Task.yield()`.** Ersetzt durch ein Kettenspitzen-Modell:
   jeder Aufrufer, dessen Anforderung von der aktuellen Kettenspitze nicht erfüllt wird, verkettet
   synchron ein eigenes neues Segment an die dann aktuelle Spitze und kehrt garantiert erst zurück,
   sobald ein Segment mit mindestens seiner eigenen Generation abgeschlossen ist – kein
   Executor-Fairness-Vertrauen mehr nötig. Eine erste Zwischenfassung mit einem koaleszierenden
   `ausstehendesHeute` schloss den Mehrfachänderungsfall noch nicht vollständig (bei mehreren dicht
   aufeinanderfolgenden Anforderungen konnte ein Aufrufer an ein zu schwach besetztes
   Zwischensegment anhängen); das Kettenspitzen-Modell (Commit `79210f0`) schließt das strukturell,
   belegt durch einen deterministischen Drei-Segment-Actor-Test (Commit `5aec211`, über einen
   `@testable`-Testhaken, kein `Task.yield()`).
3. **R-2 – Ladegeneration in `AusgabenListeAnsicht`.** Ein eigener, unabhängig getesteter
   `Ladekoordinator`-Typ (`Ausgaben/Infrastruktur/Ladekoordinator.swift`) stellt sicher, dass von
   zwei überlappenden `laden()`-Durchläufen nur der zuletzt gestartete seine Ergebnisse in `@State`
   schreibt. Vier deterministische Unit-Tests im (zuvor leeren) `AusgabenTests`-Target. Commit
   `cda75d9` (Ladegeneration), `79210f0` (Auslagerung in `Ladekoordinator` samt Tests).
4. **Cancellation-Verhalten bei kooperativ abbrechbaren Aufrufern.** Ein Actor-Test belegt: Bricht
   ein wartender Aufrufer kooperativ ab, während sein Segment noch läuft, läuft der Laufkörper
   nachweislich bis zum Ende durch und die Sperre wird nicht vorzeitig geräumt. Zusätzlich läuft in
   P8 kein UI-Aufrufer von `WiederholungsRegelverwaltung`/`WiederholungsErzeugungsLauf` über einen an
   die View-Lebensdauer gebundenen `.task`-Modifier (P8-Akzeptanzmatrix Abschnitt 3.4 Punkt 4,
   Invariante 8). Commit `cda75d9`.

Alle vier Punkte sind mit deterministischen Tests belegt (kein `Task.yield()`/Timing im finalen
Stand) und über die vollständige SPM-Suite sowie den realen App-Start-XCUITest
(`WiederholungErzeugungAppStartUITests`) verifiziert.
