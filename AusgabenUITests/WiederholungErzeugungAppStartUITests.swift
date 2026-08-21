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
        // werden). Der stärkere Nachweis dafür ist unten die tatsächlich erscheinende Tableiste –
        // ein separates, kurz getimtes `XCTAssertFalse(ueberspringen.waitForExistence(...))` wäre
        // schwächer: Bliebe `erfordertEinrichtung` fälschlich `true`, existiert die Tableiste nie und
        // `ausgabenTab.waitForExistence(...)` unten schlägt mit eindeutiger Ursache fehl.
        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 3))
        ausgabenTab.tap()

        // `element(mitText:)` (exakter Label-Vergleich) trifft eine `AusgabenZeile` nie: SwiftUI
        // fasst Kategorie/Betrag/Datum zu einem kombinierten Accessibility-Label zusammen (siehe
        // `UITestUnterstuetzung.element(dasEnthaelt:)`-Dokumentation) – deshalb wie bei allen
        // übrigen Betrags-Asserts im Projekt `dasEnthaelt:` statt `mitText:`. Auch ohne das
        // Eurozeichen geprüft: `Geldbetrag.formatiert()` setzt vor „€" ein geschütztes Leerzeichen
        // (U+00A0), kein ASCII-Leerzeichen (Opus-Review-Befund B-1).
        XCTAssertTrue(
            app.element(dasEnthaelt: "9,99").waitForExistence(timeout: 5),
            "Der App-Start-Auslöser muss ohne jede manuelle Interaktion wiederkehrend erzeugte Ausgaben sichtbar hinterlassen."
        )
    }
}
