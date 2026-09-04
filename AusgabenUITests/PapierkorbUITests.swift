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
        // Seit P9.1 Schritt 5 existiert „Bar" bereits als zusätzliche Zeile vor diesem Eintrag –
        // Scroll-Ausweich gegen den dokumentierten Fallstrick „Lists sind lazy"
        // (`docs/testing/README.md`), analog `SicherungImportUITests`.
        XCTAssertTrue(scrolleBisSichtbar(papierkorbEintrag, in: app))
        papierkorbEintrag.tap()
        XCTAssertTrue(app.descendants(matching: .any)["papierkorb.liste"].waitForExistence(timeout: 3))
    }

    /// Sucht `element`, scrollt bei Bedarf mehrfach nach oben – Ausweich gegen den dokumentierten
    /// Fallstrick „Lists sind lazy" (`docs/testing/README.md`), analog `SicherungImportUITests`.
    @MainActor
    private func scrolleBisSichtbar(_ element: XCUIElement, in app: XCUIApplication, maxVersuche: Int = 4) -> Bool {
        for _ in 0..<maxVersuche {
            if element.waitForExistence(timeout: 1) { return true }
            app.swipeUp()
        }
        return element.waitForExistence(timeout: 1)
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
