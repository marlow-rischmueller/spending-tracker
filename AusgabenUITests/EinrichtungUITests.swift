//
//  EinrichtungUITests.swift
//  AusgabenUITests
//

import XCTest

/// UI-Tests für den überspringbaren Einrichtungsablauf (F-01, `EinrichtungAnsicht`).
final class EinrichtungUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testEinrichtungWirdBeimErstenStartMitStandardkategorienAngezeigt() throws {
        let app = starteAppFrisch()

        XCTAssertTrue(app.descendants(matching: .any)["einrichtung.ansicht"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.element(mitText: "Sonstiges").waitForExistence(timeout: 2))
        XCTAssertTrue(app.element(mitText: "Lebensmittel").exists)
    }

    @MainActor
    func testUeberspringenLegtStandardkategorienAnUndOeffnetTabLeiste() throws {
        let app = starteAppFrisch()

        let ueberspringen = app.buttons["einrichtung.ueberspringen"]
        XCTAssertTrue(ueberspringen.waitForExistence(timeout: 3))
        ueberspringen.tap()

        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()

        XCTAssertTrue(
            app.element(mitText: "Sonstiges").waitForExistence(timeout: 3),
            "Übersprungene Einrichtung muss dennoch alle Standardkategorien angelegt haben (F-01)."
        )
        XCTAssertTrue(app.element(mitText: "Abos & Verträge").exists)
    }

    @MainActor
    func testFertigUebernimmtEingegebeneZahlungsquelle() throws {
        let app = starteAppFrisch()

        let textfeld = app.textFields["einrichtung.zahlungsquelle.textfeld"]
        XCTAssertTrue(textfeld.waitForExistence(timeout: 3))
        textfeld.tap()
        textfeld.typeText("Girokonto")
        app.buttons["einrichtung.zahlungsquelle.hinzufuegen"].tap()

        let fertig = app.buttons["einrichtung.fertig"]
        XCTAssertTrue(fertig.waitForExistence(timeout: 2))
        fertig.tap()

        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()

        XCTAssertTrue(
            app.element(mitText: "Girokonto").waitForExistence(timeout: 3),
            "Beim Abschluss über „Fertig“ eingegebene Zahlungsquellen müssen übernommen werden."
        )
    }

    @MainActor
    func testUeberspringenUebernimmtEntwurfszahlungsquelleNicht() throws {
        let app = starteAppFrisch()

        let textfeld = app.textFields["einrichtung.zahlungsquelle.textfeld"]
        XCTAssertTrue(textfeld.waitForExistence(timeout: 3))
        textfeld.tap()
        textfeld.typeText("Nicht übernehmen")
        app.buttons["einrichtung.zahlungsquelle.hinzufuegen"].tap()

        app.buttons["einrichtung.ueberspringen"].tap()

        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()

        XCTAssertFalse(
            app.element(mitText: "Nicht übernehmen").waitForExistence(timeout: 2),
            "„Überspringen“ darf nur eingetragene, aber nicht bestätigte Zahlungsquellen nicht speichern."
        )
    }
}
