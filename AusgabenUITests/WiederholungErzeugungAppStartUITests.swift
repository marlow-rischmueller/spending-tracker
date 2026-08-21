//
//  WiederholungErzeugungAppStartUITests.swift
//  AusgabenUITests
//

import XCTest

/// UI-Test für den App-Start-Auslöser der wiederkehrenden Erzeugung (P7, ADR-005 §4.5, Entscheidung 12
/// der P7-Akzeptanzmatrix). P7 liefert keine Regelverwaltungs-UI (das bleibt P8) – die geseedete
/// Beispielserie wird deshalb über `UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE=1` direkt über die
/// Repository-Schicht angelegt, bevor der reguläre App-Start-Auslöser läuft.
final class WiederholungErzeugungAppStartUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFaelligeSerieErzeugtBeimAppStartSichtbareAusgabenOhneManuelleInteraktion() throws {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TESTS_IN_MEMORY_SPEICHER"] = "1"
        app.launchEnvironment["UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE"] = "1"
        app.launch()

        // Die geseedete Serie legt intern bereits die Standardkategorien an (Voraussetzung, damit die
        // wiederkehrend erzeugten Ausgaben ohne den überspringbaren Einrichtungsablauf sichtbar
        // werden) – der Einrichtungsablauf selbst darf hier also nicht erscheinen.
        let ueberspringen = app.buttons["einrichtung.ueberspringen"]
        XCTAssertFalse(
            ueberspringen.waitForExistence(timeout: 1),
            "Der Einrichtungsablauf darf nach einer geseedeten Testserie nicht erneut erscheinen."
        )

        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 3))
        ausgabenTab.tap()

        XCTAssertTrue(
            app.element(mitText: "9,99 €").waitForExistence(timeout: 5),
            "Der App-Start-Auslöser muss ohne jede manuelle Interaktion wiederkehrend erzeugte Ausgaben sichtbar hinterlassen."
        )
    }
}
