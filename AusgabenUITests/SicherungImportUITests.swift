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
/// analog zu `UI_TESTS_IN_MEMORY_SPEICHER`. Die Testdateien selbst enthalten feste, in diesem Test
/// hartkodierte UUIDs statt der zur Laufzeit zufällig vergebenen lokalen IDs – ein echter
/// UUID-Gleichstand-Konflikt mit dem lokalen Bestand (Ebene 3 der P6-Akzeptanzmatrix) ist über einen
/// reinen Black-Box-UI-Test daher nicht erreichbar; dieser Fall ist stattdessen an der Domain-/
/// Persistenzgrenze vollständig abgedeckt (`ImportOrchestrierungTests`,
/// `ImportSchreiberPersistenzTests`).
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
}

/// Baut minimale, referenztestbare `SicherungsDatei`-JSON-Dateien mit festen UUIDs (siehe
/// Typdokumentation oben) in ein temporäres Verzeichnis.
private enum Testdateien {
    private static func neuePfad() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
    }

    private static func schreibe(_ json: String) -> URL {
        let url = neuePfad()
        try? json.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    private static let kopf = """
        "formatVersion": 1,
        "erstelltAm": {"jahr": 2026, "monat": 8, "tag": 1},
        "appVersion": "1.0",
        "geraeteID": "11111111-1111-1111-1111-111111111111"
        """

    /// Eine vollständige, referentiell gültige Datei (eine neue Kategorie + eine neue, zugehörige
    /// Ausgabe) – geeignet für den Modus „zusammenführen" ohne jeden Konflikt.
    static func schreibeGueltigeZusammenfuehrenDatei() -> URL {
        schreibe(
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
