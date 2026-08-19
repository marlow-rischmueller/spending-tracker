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
/// `zusammenfuehrenSchreiben` schreibt die Änderungskennung einer „neu" oder „aktualisiert"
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

    @MainActor
    private func oeffneSicherungen(_ app: XCUIApplication) {
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        let sicherungEintrag = app.descendants(matching: .any)["verwaltung.sicherung.eintrag"]
        XCTAssertTrue(sicherungEintrag.waitForExistence(timeout: 3))
        sicherungEintrag.tap()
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
        let app = XCUIApplication()
        app.launchEnvironment["UI_TESTS_IN_MEMORY_SPEICHER"] = "1"
        app.launchEnvironment["UI_TESTS_IMPORT_DATEI_PFAD"] = dateiURL.path
        app.launch()
        let ueberspringen = app.buttons["einrichtung.ueberspringen"]
        if ueberspringen.waitForExistence(timeout: 3) {
            ueberspringen.tap()
        }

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
        let app = XCUIApplication()
        app.launchEnvironment["UI_TESTS_IN_MEMORY_SPEICHER"] = "1"
        app.launchEnvironment["UI_TESTS_IMPORT_DATEI_PFAD"] = dateiURL.path
        app.launch()
        let ueberspringen = app.buttons["einrichtung.ueberspringen"]
        if ueberspringen.waitForExistence(timeout: 3) {
            ueberspringen.tap()
        }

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
    /// ist ‚Fortfahren' ohne Entscheidung für jeden Konflikt gesperrt (kein stiller Standard)" sowie
    /// „Abbruch … während offener Konfliktentscheidungen hinterlässt keinen neuen Eintrag in der
    /// Sicherungen-Liste". Siehe Typdokumentation oben für die deterministische Konstruktion des
    /// Konflikts über zwei sequenzielle Importe derselben Datei-ID mit abweichender `geraeteID`.
    @MainActor
    func testFortfahrenIstBeiUnentschiedenemKonfliktGesperrt() throws {
        let dateiURL = Testdateien.neuerFesterPfad()
        Testdateien.schreibeGueltigeZusammenfuehrenDatei(an: dateiURL)

        let app = XCUIApplication()
        app.launchEnvironment["UI_TESTS_IN_MEMORY_SPEICHER"] = "1"
        app.launchEnvironment["UI_TESTS_IMPORT_DATEI_PFAD"] = dateiURL.path
        app.launch()
        let ueberspringen = app.buttons["einrichtung.ueberspringen"]
        if ueberspringen.waitForExistence(timeout: 3) {
            ueberspringen.tap()
        }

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
    /// Ausgabe) – geeignet für den Modus „zusammenführen" ohne jeden Konflikt. Die Kategorie trägt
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
}
