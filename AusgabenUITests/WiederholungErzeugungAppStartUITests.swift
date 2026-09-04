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
        // Wie alle fachfremden UI-Tests (`starteAppFrisch`-Vorgabe): Der Test prüft die
        // Wiederholungserzeugung, nicht den Erfassungsfokus (D-5) – ohne diese Variable öffnet das
        // automatisch fokussierte Betragsfeld die Tastatur und beeinträchtigt den Tab-Wechsel unten.
        app.launchEnvironment["UI_TESTS_AUTOFOKUS_DEAKTIVIERT"] = "1"
        app.launchEnvironment["UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE"] = "1"
        app.launch()

        // Die automatische Ersteinrichtung (P9.1 Schritt 5) legt die Standardkategorien bereits vor
        // diesem Seed an; der interne `abschliessen(...)`-Aufruf in
        // `seedeWiederholungsTestserieFallsAngefordert(...)` ist dadurch ein garantiertes No-op (siehe
        // dessen Dokumentation in `AusgabenApp.swift`). Der Nachweis unten ist die tatsächlich
        // erscheinende Tableiste, nicht das Fehlen eines Einrichtungsbildschirms – den gibt es seit
        // Schritt 5 ohnehin nicht mehr.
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
