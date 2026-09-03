//
//  PapierkorbUITests.swift
//  AusgabenUITests
//

import XCTest

/// UI-Test für den Papierkorb (F-10, UC-08, `PapierkorbAnsicht`).
final class PapierkorbUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Erfasst eine Ausgabe über eine Schnellkategorie und verschiebt sie unmittelbar danach über
    /// „Rückgängig" in den Papierkorb (`ErfassungAnsicht.rueckgaengigMachen`, `Ausgabe.geloescht(am:)`)
    /// – neben der seit D-6 vorhandenen „In den Papierkorb"-Aktion im Bearbeiten-Formular
    /// (`ErfassungDetailUITests.testInDenPapierkorbVerschobeneAusgabeErscheintImPapierkorbUndKannWiederhergestelltWerden`)
    /// der zweite reguläre UI-Pfad, über den eine Ausgabe im Papierkorb landet.
    @MainActor
    private func erfasseUndVerschiebeInDenPapierkorb(_ app: XCUIApplication) {
        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("12,50")

        let schnellkategorie = app.element(mitText: "Lebensmittel")
        XCTAssertTrue(schnellkategorie.waitForExistence(timeout: 3))
        schnellkategorie.tap()

        let rueckgaengig = app.buttons["erfassung.rueckgaengig.schaltflaeche"]
        XCTAssertTrue(rueckgaengig.waitForExistence(timeout: 3))
        rueckgaengig.tap()
    }

    @MainActor
    private func oeffnePapierkorb(_ app: XCUIApplication) {
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        let papierkorbEintrag = app.descendants(matching: .any)["verwaltung.papierkorb.eintrag"]
        XCTAssertTrue(papierkorbEintrag.waitForExistence(timeout: 3))
        papierkorbEintrag.tap()
        XCTAssertTrue(app.descendants(matching: .any)["papierkorb.liste"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testGeloeschteAusgabeErscheintImPapierkorbUndKannWiederhergestelltWerden() throws {
        let app = starteAppNachEinrichtung()

        erfasseUndVerschiebeInDenPapierkorb(app)

        oeffnePapierkorb(app)
        XCTAssertTrue(
            app.element(mitText: "Lebensmittel").waitForExistence(timeout: 3),
            "Die gelöschte Ausgabe muss im Papierkorb erscheinen."
        )

        app.buttons["papierkorb.wiederherstellen.schaltflaeche"].tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["papierkorb.leer"].waitForExistence(timeout: 3),
            "Nach der Wiederherstellung muss der Papierkorb wieder leer sein."
        )

        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 3))
        ausgabenTab.tap()
        XCTAssertTrue(
            app.element(mitText: "Lebensmittel").waitForExistence(timeout: 3),
            "Eine wiederhergestellte Ausgabe muss wieder in der regulären Liste erscheinen."
        )
    }
}
