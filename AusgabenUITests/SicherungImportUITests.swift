//
//  SicherungImportUITests.swift
//  AusgabenUITests
//

import XCTest

/// UI-Tests für Sicherungen (F-22) und den Import-Ablauf (F-21, `SicherungenAnsicht`,
/// `ImportAnsicht`).
///
/// Der Import-Dateidialog (`UIDocumentPickerViewController`) lässt sich nicht zuverlässig über
/// XCUITest bedienen. `ImportAnsicht` liest deshalb testweise über die Launch-Umgebungsvariable
/// `UI_TESTS_IMPORT_DATEI_PFAD` eine vorbereitete Datei ein, statt den System-Dialog zu öffnen –
/// analog zu `UI_TESTS_IN_MEMORY_SPEICHER`.
///
/// Ein echter UUID-Gleichstand-Konflikt mit dem lokalen Bestand **ist** über einen reinen
/// Black-Box-UI-Test deterministisch erreichbar (Opus-Review-Befund B-2, gezielte Nachprüfung des
/// P6-Reviews – eine frühere Fassung dieses Kommentars behauptete fälschlich das Gegenteil):
/// `zusammenfuehrenSchreiben` schreibt die Änderungskennung einer „neu“ oder „aktualisiert“
/// klassifizierten Fassung **unverändert** aus der Datei (ADR-009 §4.4/§4.5, siehe
/// `ImportSchreiber+SwiftDataSpeicher.swift`). Ein erster Import einer Testdatei mit fest
/// hartkodierter `id`/`revision`/`geraeteID` hinterlässt also lokal exakt diese Kennung. Ein zweiter
/// Import derselben `id`/`revision` mit **abweichender** `geraeteID` trifft danach garantiert auf
/// `Vorrang.konflikt` (ADR-009 §4.5) – vollständig ohne Kenntnis einer zur Laufzeit zufällig
/// vergebenen lokalen ID. `testFortfahrenIstBeiUnentschiedenemKonfliktGesperrt` nutzt genau das.
final class SicherungImportUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - P4-Abgleich beim App-Start (Matrix Abschnitt 6, Opus-Review-Befund B-13)

    @MainActor
    func testStartpruefungBenenntFehlendesLogoNamentlich() throws {
        // `UI_TESTS_LOGO_LUECKE` legt beim Start einen Händler mit Logo-Deskriptor ohne zugehörige
        // Datei an – genau der Zustand, den ein nach dem Datenbank-Commit abgebrochener Import
        // hinterlässt. Die Startprüfung selbst läuft unverändert.
        let app = starteAppNachEinrichtung(mitLogoLuecke: true)
        oeffneSicherungen(app)

        let name = "Testhaendler ohne Logodatei"
        XCTAssertTrue(
            scrolleBisSichtbar(app.element(dasEnthaelt: name), in: app),
            "Der Start muss die Lücke namentlich benennen, nicht nur als Anzahl."
        )

        let ausblenden = app.buttons["sicherung.startpruefung.verstanden.schaltflaeche"]
        XCTAssertTrue(scrolleBisSichtbar(ausblenden, in: app))
        ausblenden.tap()
        XCTAssertFalse(
            app.element(dasEnthaelt: name).waitForExistence(timeout: 1),
            "Nach dem Ausblenden verschwindet der Hinweis."
        )
    }

    @MainActor
    func testOhneLueckeErscheintKeinStarthinweis() throws {
        let app = starteAppNachEinrichtung()
        oeffneSicherungen(app)

        XCTAssertFalse(
            app.buttons["sicherung.startpruefung.verstanden.schaltflaeche"].waitForExistence(timeout: 2),
            "Im Regelfall bleibt der Ablauf unverändert und der Abschnitt unsichtbar."
        )
    }

    @MainActor
    private func oeffneSicherungen(_ app: XCUIApplication) {
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        let sicherungEintrag = app.descendants(matching: .any)["verwaltung.sicherung.eintrag"]
        // „Lists sind lazy“ (docs/testing/README.md): der Sicherungseintrag ist die letzte Zeile der
        // Verwaltungsliste. Beobachtet (nicht als Mechanismus verifiziert): Ein erneutes Antippen des
        // bereits aktiven Tabs (wie hier bei jedem zweiten Aufruf innerhalb desselben Tests) macht den
        // Eintrag wieder unauffindbar, sobald zuvor angelegte Zahlungsquellen ihn unter den sichtbaren
        // Bereich schieben (B-6-Test) – ohne diesen Scroll-Ausweich schlägt der nachfolgende Aufruf fehl.
        XCTAssertTrue(scrolleBisSichtbar(sicherungEintrag, in: app))
        sicherungEintrag.tap()
    }

    /// Sucht `element`, scrollt bei Bedarf mehrfach nach oben – Ausweich gegen den dokumentierten
    /// Fallstrick „Lists sind lazy“ (`docs/testing/README.md`): SwiftUI `List` materialisiert Zeilen
    /// außerhalb des Viewports nicht, ein reiner `.exists`-Check schlägt dann fehl, obwohl das Element
    /// nach Scrollen vorhanden wäre.
    @MainActor
    @discardableResult
    private func scrolleBisSichtbar(_ element: XCUIElement, in app: XCUIApplication, maxVersuche: Int = 4) -> Bool {
        for _ in 0..<maxVersuche {
            if element.waitForExistence(timeout: 1) { return true }
            app.swipeUp()
        }
        return element.waitForExistence(timeout: 1)
    }

    // MARK: - Sicherungen

    @MainActor
    func testJetztSichernErzeugtSichtbarenNeuenStand() throws {
        let app = starteAppNachEinrichtung()
        oeffneSicherungen(app)

        XCTAssertTrue(app.descendants(matching: .any)["sicherung.leer"].waitForExistence(timeout: 3))

        app.buttons["sicherung.jetzt_sichern.schaltflaeche"].tap()

        XCTAssertTrue(app.descendants(matching: .any)["sicherung.liste"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.descendants(matching: .any)["sicherung.zeile"].firstMatch.waitForExistence(timeout: 3))
    }

    // MARK: - Import

    @MainActor
    private func oeffneImport(_ app: XCUIApplication) {
        oeffneSicherungen(app)
        let importSchaltflaeche = app.buttons["sicherung.import.schaltflaeche"]
        XCTAssertTrue(importSchaltflaeche.waitForExistence(timeout: 3))
        importSchaltflaeche.tap()
        XCTAssertTrue(app.descendants(matching: .any)["import.ansicht"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testWirkungsuebersichtIstVorDerBestaetigungSichtbarUndAbbruchHinterlaesstKeineSicherung() throws {
        let dateiURL = Testdateien.schreibeGueltigeZusammenfuehrenDatei()
        let app = starteAppNachEinrichtung(mitImportDatei: dateiURL.path)

        oeffneImport(app)
        app.buttons["import.datei_waehlen.schaltflaeche"].tap()

        let wirkungsuebersicht = app.descendants(matching: .any)["import.wirkungsuebersicht"]
        XCTAssertTrue(
            wirkungsuebersicht.waitForExistence(timeout: 5),
            "Die Wirkungsübersicht muss vor jeder Bestätigung sichtbar sein."
        )

        app.buttons["import.abbrechen.schaltflaeche"].tap()

        oeffneSicherungen(app)
        XCTAssertTrue(
            app.descendants(matching: .any)["sicherung.leer"].waitForExistence(timeout: 3),
            "Ein Abbruch vor der finalen Bestätigung darf keinen neuen Sicherungsstand hinterlassen."
        )
    }

    @MainActor
    func testReferentiellUnvollstaendigeDateiZeigtFehlermeldungOhneNeuenSicherungsstand() throws {
        let dateiURL = Testdateien.schreibeHaengendeReferenzDatei()
        let app = starteAppNachEinrichtung(mitImportDatei: dateiURL.path)

        oeffneImport(app)
        app.buttons["import.datei_waehlen.schaltflaeche"].tap()

        XCTAssertTrue(
            app.alerts.firstMatch.waitForExistence(timeout: 5),
            "Eine referentiell unvollständige Datei muss vor jeder Bestätigung eine deutsche Fehlermeldung zeigen."
        )
        app.alerts.buttons.firstMatch.tap()

        // Der Import-Ablauf bleibt nach der Fehlermeldung auf Schritt 1 (Datei wählen) – die Sheet
        // muss noch aktiv geschlossen werden, bevor die Tab-Leiste wieder erreichbar ist.
        app.buttons["import.abbrechen.schaltflaeche"].tap()

        oeffneSicherungen(app)
        XCTAssertTrue(
            app.descendants(matching: .any)["sicherung.leer"].waitForExistence(timeout: 3),
            "Eine abgelehnte Datei darf keinen neuen Sicherungsstand erzeugen."
        )
    }

    /// Ebene-3-Pflicht-Test (P6-Akzeptanzmatrix): „bei ‚zusammenführen' mit mindestens einem Konflikt
    /// ist ‚Fortfahren' ohne Entscheidung für jeden Konflikt gesperrt (kein stiller Standard)“ sowie
    /// „Abbruch … während offener Konfliktentscheidungen hinterlässt keinen neuen Eintrag in der
    /// Sicherungen-Liste“. Siehe Typdokumentation oben für die deterministische Konstruktion des
    /// Konflikts über zwei sequenzielle Importe derselben Datei-ID mit abweichender `geraeteID`.
    @MainActor
    func testFortfahrenIstBeiUnentschiedenemKonfliktGesperrt() throws {
        let dateiURL = Testdateien.neuerFesterPfad()
        Testdateien.schreibeGueltigeZusammenfuehrenDatei(an: dateiURL)

        let app = starteAppNachEinrichtung(mitImportDatei: dateiURL.path)

        // Schritt 1: Erster, konfliktfreier Import legt die lokale Kategorie mit exakt der in der
        // Datei hartkodierten Änderungskennung an (revision: 1, geraeteID: 1111…) und erzeugt dabei
        // die erste Vorab-Sicherung.
        oeffneImport(app)
        app.buttons["import.datei_waehlen.schaltflaeche"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["import.wirkungsuebersicht"].waitForExistence(timeout: 5)
        )
        app.buttons["import.fortfahren.schaltflaeche"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["import.ergebnis"].waitForExistence(timeout: 5))
        app.buttons["import.ergebnis.ok.schaltflaeche"].tap()

        oeffneSicherungen(app)
        // Absolute Trefferzahlen von `matching(identifier:)` hängen davon ab, wie viele
        // Accessibility-Knoten SwiftUI/UIKit je Listenzeile intern erzeugen (Implementierungsdetail,
        // nicht Teil des Vertrags) – deshalb wird hier und im Folgenden relativ verglichen (vorher/
        // nachher), nicht gegen eine hartkodierte absolute Zahl.
        let anzahlNachErstemImport = sicherungszeilenAnzahl(app)
        XCTAssertGreaterThan(anzahlNachErstemImport, 0, "Der erste, erfolgreiche Import muss eine Sicherung anlegen.")

        // Schritt 2: Dieselbe Datei wird jetzt durch eine Fassung mit identischer id/revision, aber
        // abweichender geraeteID ersetzt – ein deterministischer, echter Konflikt beim zweiten Import.
        Testdateien.schreibeKonfliktierendeDatei(an: dateiURL)

        app.buttons["sicherung.import.schaltflaeche"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["import.ansicht"].waitForExistence(timeout: 3))
        app.buttons["import.datei_waehlen.schaltflaeche"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["import.wirkungsuebersicht"].waitForExistence(timeout: 5)
        )

        let fortfahren = app.buttons["import.fortfahren.schaltflaeche"]
        XCTAssertTrue(fortfahren.waitForExistence(timeout: 3))
        XCTAssertFalse(
            fortfahren.isEnabled,
            "Bei mindestens einem unentschiedenen Konflikt darf „Fortfahren“ nicht nutzbar sein."
        )

        // Schritt 3: Abbruch bei offenem Konflikt darf keinen neuen Sicherungsstand hinterlassen.
        app.buttons["import.abbrechen.schaltflaeche"].tap()
        oeffneSicherungen(app)
        let anzahlNachAbbruch = sicherungszeilenAnzahl(app)
        XCTAssertEqual(
            anzahlNachAbbruch, anzahlNachErstemImport,
            "Ein Abbruch während einer offenen Konfliktentscheidung darf keinen neuen Sicherungsstand hinterlassen."
        )

        // Schritt 4: Nach einer expliziten Sammelentscheidung wird „Fortfahren“ nutzbar, und der
        // abgeschlossene Import legt die zweite Sicherung an.
        app.buttons["sicherung.import.schaltflaeche"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["import.ansicht"].waitForExistence(timeout: 3))
        app.buttons["import.datei_waehlen.schaltflaeche"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["import.wirkungsuebersicht"].waitForExistence(timeout: 5)
        )

        let alleLokaleBehalten = app.buttons["import.konflikt.alle_lokale_behalten.schaltflaeche"]
        XCTAssertTrue(alleLokaleBehalten.waitForExistence(timeout: 3))
        alleLokaleBehalten.tap()
        XCTAssertTrue(
            fortfahren.isEnabled,
            "Nach einer Entscheidung für jeden Konflikt muss „Fortfahren“ nutzbar sein."
        )

        fortfahren.tap()
        XCTAssertTrue(app.descendants(matching: .any)["import.ergebnis"].waitForExistence(timeout: 5))
        app.buttons["import.ergebnis.ok.schaltflaeche"].tap()

        oeffneSicherungen(app)
        let anzahlNachZweitemImport = sicherungszeilenAnzahl(app)
        XCTAssertGreaterThan(
            anzahlNachZweitemImport, anzahlNachAbbruch,
            "Der zweite, abgeschlossene Import muss eine weitere Sicherung anlegen."
        )
    }

    @MainActor
    private func sicherungszeilenAnzahl(_ app: XCUIApplication) -> Int {
        app.descendants(matching: .any).matching(identifier: "sicherung.zeile").count
    }

    // MARK: - Wirkung auf die Standard-Zahlungsquelle (Opus-Review-Befund B-6)

    @MainActor
    private func oeffneVerwaltungsliste(_ app: XCUIApplication) {
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))
    }

    /// Opus-Review-Befund B-6 (Schritt 4, gezielte Nachprüfung; erneut nachgebessert in Schritt 5
    /// nach REVISION_REQUIRED – siehe unten). Dass der Abschnitt `import.standardquelle` tatsächlich
    /// vor „Fortfahren“ erscheint, war bislang nur auf der Datenebene abgesichert
    /// (`StandardquellenWirkung`, `StandardZahlungsquelleImportPersistenzTests`). Baut über die
    /// reguläre Verwaltungs-UI eine lokal bereits markierte Standardquelle auf.
    /// `VerwaltungAnsicht.zahlungsquelleAnlegen(...)` vergibt `sortierung: bestehende.count`. Seit
    /// P9.1 Schritt 5 legt die automatische Ersteinrichtung bereits „Bar“ mit `sortierung: 0` an, bevor
    /// dieser Test läuft – „Lokal-Standard“ entsteht deshalb mit `sortierung: 1`, „Lokal-Zweite“ mit
    /// `sortierung: 2`. Eine zweite lokale Quelle ist nötig, weil E-10 Ableitungsregel 2 eine einzige
    /// aktive Quelle ohne jede Markierungshandlung bereits zur wirksamen Standardquelle machen würde –
    /// `zahlungsquelle.standard.festlegen.schaltflaeche` existiert dann gar nicht (siehe
    /// `StandardZahlungsquelleUITests.testEinzigeZahlungsquelleIstAlsStandardGekennzeichnet`).
    /// Der anschließende Import bringt im Modus „zusammenführen“ eine neue, ebenfalls markierte, aber
    /// eindeutig nachrangige Quelle (`sortierung: 100`, keine ID-Kollision, also kein Konflikt).
    /// **Nachbesserung (REVISION_REQUIRED, Befund 1):** Die Fixture trug ursprünglich `sortierung: 1`
    /// – identisch mit „Lokal-Standard“ nach Einführung des automatischen „Bar“. Regel 4 hätte den
    /// Gleichstand über die zur Testlaufzeit zufällig vergebene lokale UUID entschieden statt über die
    /// sortierung, der Test hätte seine eigentliche Behauptung nicht mehr deterministisch belegt.
    /// `sortierung: 100` liegt bewusst deutlich oberhalb jeder in diesem Test lokal erzeugten Quelle
    /// (inkl. „Bar“ mit `sortierung: 0`), damit Regel 4 „Lokal-Standard“ eindeutig über die sortierung
    /// gewinnt. Nach E-10 Regel 4 gewinnt die kleinere `sortierung`: „Lokal-Standard“ (`1`) bleibt
    /// wirksame Standardquelle, die eingehende Markierung wird verworfen – dieselbe Konstellation wie
    /// `StandardZahlungsquelleImportPersistenzTests.testMergeNormalisiert`, hier erstmals über die UI
    /// belegt, **vor** jeder Bestätigung.
    @MainActor
    func testStandardquellenAbschnittZeigtVerworfeneMarkierungUndKuenftigeStandardquelleVorBestaetigung() throws {
        let dateiURL = Testdateien.neuerFesterPfad()
        let app = starteAppNachEinrichtung(mitImportDatei: dateiURL.path)

        // Vorbereitung: zwei lokale Zahlungsquellen anlegen (siehe Dokumentation oben) und die erste
        // als Standard festlegen.
        oeffneVerwaltungsliste(app)
        for name in ["Lokal-Standard", "Lokal-Zweite"] {
            app.buttons["verwaltung.zahlungsquelle.neu.schaltflaeche"].tap()
            let nameFeld = app.textFields["stammdaten.formular.name"]
            XCTAssertTrue(nameFeld.waitForExistence(timeout: 2))
            nameFeld.tap()
            nameFeld.typeText(name)
            app.buttons["stammdaten.formular.speichern"].tap()
            // Seit P9.1 Schritt 5 existiert „Bar" bereits als zusätzliche Zeile vor beiden hier
            // angelegten Quellen – Scroll-Ausweich gegen „Lists sind lazy" wie bei `oeffneSicherungen(_:)`.
            XCTAssertTrue(scrolleBisSichtbar(app.element(mitText: name), in: app))
        }

        app.element(mitText: "Lokal-Standard").tap()
        XCTAssertTrue(app.descendants(matching: .any)["zahlungsquelle.detail"].waitForExistence(timeout: 3))
        app.buttons["zahlungsquelle.standard.festlegen.schaltflaeche"].tap()
        XCTAssertTrue(app.element(dasEnthaelt: "Für neue Ausgaben").waitForExistence(timeout: 3))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))

        // Importdatei: eine neue, ebenfalls markierte, aber nachrangige Quelle – keine ID-Kollision,
        // also ein reiner Neuanlage-Fall ohne Konflikt.
        Testdateien.schreibeMarkierteNeueZahlungsquelleDatei(an: dateiURL)

        oeffneImport(app)
        app.buttons["import.datei_waehlen.schaltflaeche"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["import.wirkungsuebersicht"].waitForExistence(timeout: 5)
        )

        let standardquelleAbschnitt = app.descendants(matching: .any)["import.standardquelle"]
        XCTAssertTrue(
            standardquelleAbschnitt.waitForExistence(timeout: 5),
            "Der Abschnitt „Standard-Zahlungsquelle“ muss vor der Bestätigung erscheinen, wenn der Import eine Markierung verwirft."
        )

        // Belastbarer Nachweis statt bloßem appweiten Namensvorkommen (analog
        // `ErfassungDetailUITests`, Zeile mit „7,50“ und „Aldi Süd“ im selben Element). `.accessibilityIdentifier("import.standardquelle")`
        // auf der `Section` in `ImportAnsicht.standardquellenAbschnitt` wird von SwiftUI nicht auf
        // einen einzelnen Container-Knoten abgebildet, sondern auf **jede** `StaticText`-Zeile der
        // Section einzeln vererbt (belegt über die Accessibility-Hierarchie eines fehlgeschlagenen
        // Testlaufs: Titel-, Verworfen- und Danach-Zeile tragen alle drei denselben Identifier). Der
        // erste Treffer aus `app.descendants(matching: .any)["import.standardquelle"]` ist deshalb nur
        // die Titelzeile ohne weitere Kindelemente – ein Scoping über deren `.descendants(...)` fände
        // nie etwas. Der Nachweis sucht die konkrete Zeile stattdessen direkt über Identifier **und**
        // die kombinierte, von `LabeledContent` erzeugte Beschriftung (Label-Text und Quellenname im
        // selben Element) – das bleibt auf den Abschnitt beschränkt, weil nur dessen Zeilen den
        // Identifier tragen.
        let verworfenZeile = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ AND label CONTAINS[c] %@ AND label CONTAINS[c] %@",
                "import.standardquelle", "Markierung wird verworfen", "Datei-Standard"
            )
        ).firstMatch
        XCTAssertTrue(
            verworfenZeile.waitForExistence(timeout: 3),
            "Der Abschnitt muss ausweisen, dass die Markierung der eingehenden Quelle „Datei-Standard“ verworfen wird."
        )
        let danachZeile = app.descendants(matching: .any).matching(
            NSPredicate(
                format: "identifier == %@ AND label CONTAINS[c] %@ AND label CONTAINS[c] %@",
                "import.standardquelle", "Standard danach", "Lokal-Standard"
            )
        ).firstMatch
        XCTAssertTrue(
            danachZeile.waitForExistence(timeout: 3),
            "Der Abschnitt muss „Lokal-Standard“ als wirksame Standardquelle danach ausweisen."
        )
        // Schließt aus, dass beide Prädikate zufällig dasselbe, alle Zeilenbeschriftungen
        // konkatenierende Element treffen (siehe `UITestUnterstuetzung.element(dasEnthaelt:)`: manche
        // Container fassen ihre Kindtexte zu einem einzigen Label zusammen) – ohne diese Zusicherung
        // wäre ein solches Element mit beiden Suchbegriffen fälschlich als Beleg für zwei getrennte
        // Zeilen durchgegangen.
        XCTAssertNotEqual(
            verworfenZeile.label, danachZeile.label,
            "„Verworfen“- und „Danach“-Zeile müssen zwei unterschiedliche Elemente sein, nicht ein gemeinsamer Container."
        )

        // Ein Abbruch nach Anzeige der verworfenen Markierung darf keinen neuen Sicherungsstand
        // erzeugen – der Abschnitt zeigt nur die Wirkung eines noch nicht ausgeführten Schreibvorgangs.
        app.buttons["import.abbrechen.schaltflaeche"].tap()
        oeffneSicherungen(app)
        XCTAssertTrue(
            app.descendants(matching: .any)["sicherung.leer"].waitForExistence(timeout: 3),
            "Ein Abbruch nach Anzeige der verworfenen Markierung darf keinen neuen Sicherungsstand hinterlassen."
        )
    }
}

/// Baut minimale, referenztestbare `SicherungsDatei`-JSON-Dateien mit festen UUIDs (siehe
/// Typdokumentation oben) in ein temporäres Verzeichnis.
private enum Testdateien {
    private static func neuePfad() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
    }

    /// Ein fester Pfad für Tests, die dieselbe Datei innerhalb **einer** App-Sitzung mehrfach mit
    /// wechselndem Inhalt überschreiben (`UI_TESTS_IMPORT_DATEI_PFAD` wird nur einmal beim
    /// Programmstart gesetzt – der Pfad selbst bleibt über die Sitzung hinweg gleich, nur der
    /// Dateiinhalt ändert sich).
    static func neuerFesterPfad() -> URL {
        neuePfad()
    }

    @discardableResult
    private static func schreibe(_ json: String, an url: URL) -> URL {
        try? json.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static func schreibe(_ json: String) -> URL {
        schreibe(json, an: neuePfad())
    }

    private static let kopf = """
        "formatVersion": 1,
        "erstelltAm": {"jahr": 2026, "monat": 8, "tag": 1},
        "appVersion": "1.0",
        "geraeteID": "11111111-1111-1111-1111-111111111111"
        """

    /// Eine vollständige, referentiell gültige Datei (eine neue Kategorie + eine neue, zugehörige
    /// Ausgabe) – geeignet für den Modus „zusammenführen“ ohne jeden Konflikt. Die Kategorie trägt
    /// die feste Änderungskennung `revision: 1, geraeteID: 1111…`, die nach einem erfolgreichen
    /// Import **unverändert** lokal übernommen wird (ADR-009 §4.4) – Grundlage für den
    /// deterministischen Konflikt in `schreibeKonfliktierendeDatei(an:)`.
    private static func gueltigeZusammenfuehrenDateiJSON() -> String {
        """
        {
          \(kopf),
          "kategorien": [
            {
              "metadaten": {
                "id": "22222222-2222-2222-2222-222222222222",
                "erstelltAm": {"jahr": 2026, "monat": 8, "tag": 1},
                "geaendertAm": {"jahr": 2026, "monat": 8, "tag": 1},
                "aenderungskennung": {"revision": 1, "geraeteID": "11111111-1111-1111-1111-111111111111"}
              },
              "name": "UI-Test-Kategorie",
              "sortierung": 0,
              "istSystemkategorie": false,
              "archiviert": false,
              "istAngeheftet": false
            }
          ],
          "unterkategorien": [],
          "haendler": [],
          "zahlungsquellen": [],
          "ausgaben": [
            {
              "metadaten": {
                "id": "33333333-3333-3333-3333-333333333333",
                "erstelltAm": {"jahr": 2026, "monat": 8, "tag": 1},
                "geaendertAm": {"jahr": 2026, "monat": 8, "tag": 1},
                "aenderungskennung": {"revision": 2, "geraeteID": "11111111-1111-1111-1111-111111111111"}
              },
              "betrag": {"cent": 1000, "waehrung": "EUR"},
              "datum": {"jahr": 2026, "monat": 8, "tag": 1},
              "kategorieID": "22222222-2222-2222-2222-222222222222",
              "herkunft": {"manuell": {}}
            }
          ],
          "ausgabenGrabsteine": []
        }
        """
    }

    static func schreibeGueltigeZusammenfuehrenDatei() -> URL {
        schreibe(gueltigeZusammenfuehrenDateiJSON())
    }

    @discardableResult
    static func schreibeGueltigeZusammenfuehrenDatei(an url: URL) -> URL {
        schreibe(gueltigeZusammenfuehrenDateiJSON(), an: url)
    }

    /// Dieselbe Kategorie-`id` und -`revision` wie `gueltigeZusammenfuehrenDateiJSON()`, aber mit
    /// **abweichender** `geraeteID` – nach einem vorangegangenen Import von
    /// `schreibeGueltigeZusammenfuehrenDatei(...)` trifft dies lokal garantiert auf
    /// `Vorrang.konflikt` (gleiche Revision, unterschiedliche geraeteID, ADR-009 §4.5).
    @discardableResult
    static func schreibeKonfliktierendeDatei(an url: URL) -> URL {
        schreibe(
            """
            {
              "formatVersion": 1,
              "erstelltAm": {"jahr": 2026, "monat": 8, "tag": 2},
              "appVersion": "1.0",
              "geraeteID": "99999999-9999-9999-9999-999999999999",
              "kategorien": [
                {
                  "metadaten": {
                    "id": "22222222-2222-2222-2222-222222222222",
                    "erstelltAm": {"jahr": 2026, "monat": 8, "tag": 2},
                    "geaendertAm": {"jahr": 2026, "monat": 8, "tag": 2},
                    "aenderungskennung": {"revision": 1, "geraeteID": "99999999-9999-9999-9999-999999999999"}
                  },
                  "name": "Konflikt-Kategorie",
                  "sortierung": 0,
                  "istSystemkategorie": false,
                  "archiviert": false,
                  "istAngeheftet": false
                }
              ],
              "unterkategorien": [],
              "haendler": [],
              "zahlungsquellen": [],
              "ausgaben": [],
              "ausgabenGrabsteine": []
            }
            """,
            an: url
        )
    }

    /// Eine strukturell/fachlich gültige, aber referentiell unvollständige Datei: Die Ausgabe
    /// verweist auf eine `kategorieID`, die in derselben Datei nicht enthalten ist.
    static func schreibeHaengendeReferenzDatei() -> URL {
        schreibe(
            """
            {
              \(kopf),
              "kategorien": [],
              "unterkategorien": [],
              "haendler": [],
              "zahlungsquellen": [],
              "ausgaben": [
                {
                  "metadaten": {
                    "id": "44444444-4444-4444-4444-444444444444",
                    "erstelltAm": {"jahr": 2026, "monat": 8, "tag": 1},
                    "geaendertAm": {"jahr": 2026, "monat": 8, "tag": 1},
                    "aenderungskennung": {"revision": 1, "geraeteID": "11111111-1111-1111-1111-111111111111"}
                  },
                  "betrag": {"cent": 500, "waehrung": "EUR"},
                  "datum": {"jahr": 2026, "monat": 8, "tag": 1},
                  "kategorieID": "55555555-5555-5555-5555-555555555555",
                  "herkunft": {"manuell": {}}
                }
              ],
              "ausgabenGrabsteine": []
            }
            """
        )
    }

    /// Eine Datei mit genau einer neuen, markierten Zahlungsquelle – ihre `id` kollidiert mit keiner
    /// lokalen ID, ist also im Modus „zusammenführen“ ein reiner Neuanlage-Fall ohne Konflikt (siehe
    /// `SicherungImportUITests.testStandardquellenAbschnittZeigtVerworfeneMarkierungUndKuenftigeStandardquelleVorBestaetigung`).
    /// `sortierung: 100` ist bewusst deutlich oberhalb jeder in jenem Test lokal erzeugten Quelle
    /// („Bar“ `0`, „Lokal-Standard“ `1`, „Lokal-Zweite“ `2`) – E-10 Regel 4 muss die lokale Quelle
    /// eindeutig über die sortierung gewinnen lassen, nicht über den zur Testlaufzeit zufälligen
    /// UUID-Tiebreak (Nachbesserung nach REVISION_REQUIRED, Befund 1).
    @discardableResult
    static func schreibeMarkierteNeueZahlungsquelleDatei(an url: URL) -> URL {
        schreibe(
            """
            {
              \(kopf),
              "kategorien": [],
              "unterkategorien": [],
              "haendler": [],
              "zahlungsquellen": [
                {
                  "metadaten": {
                    "id": "66666666-6666-6666-6666-666666666666",
                    "erstelltAm": {"jahr": 2026, "monat": 8, "tag": 1},
                    "geaendertAm": {"jahr": 2026, "monat": 8, "tag": 1},
                    "aenderungskennung": {"revision": 1, "geraeteID": "11111111-1111-1111-1111-111111111111"}
                  },
                  "name": "Datei-Standard",
                  "sortierung": 100,
                  "istStandard": true,
                  "archiviert": false
                }
              ],
              "ausgaben": [],
              "ausgabenGrabsteine": []
            }
            """,
            an: url
        )
    }
}
