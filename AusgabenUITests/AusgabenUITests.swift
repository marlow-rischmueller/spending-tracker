//
//  AusgabenUITests.swift
//  AusgabenUITests
//
//  Created by Marlow Rischmüller on 13.08.26.
//

import XCTest

final class AusgabenUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAlleFuenfBereicheSindErreichbar() throws {
        let app = XCUIApplication()
        app.launch()

        let tabBar = app.tabBars.firstMatch
        for titel in ["Übersicht", "Ausgaben", "Erfassung", "Auswertungen", "Verwaltung"] {
            XCTAssertTrue(
                tabBar.buttons[titel].waitForExistence(timeout: 2),
                "Tab \(titel) sollte in der Tab-Leiste erreichbar sein."
            )
        }
    }

    @MainActor
    func testErfassungIstDerStandardbereichAufDemIPhone() throws {
        let app = XCUIApplication()
        app.launch()

        let erfassungTab = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTab.waitForExistence(timeout: 2))
        XCTAssertTrue(
            erfassungTab.isSelected,
            "F-24 verlangt Erfassung (Neue Ausgabe) als Standardansicht auf dem iPhone."
        )
    }

    @MainActor
    func testWechselZwischenBereichenZeigtErwarteteInhalte() throws {
        let app = XCUIApplication()
        app.launch()

        app.tabBars.buttons["Verwaltung"].tap()
        XCTAssertTrue(app.staticTexts["Verwaltung"].waitForExistence(timeout: 2))

        app.tabBars.buttons["Übersicht"].tap()
        XCTAssertTrue(app.staticTexts["Übersicht"].waitForExistence(timeout: 2))
    }

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
