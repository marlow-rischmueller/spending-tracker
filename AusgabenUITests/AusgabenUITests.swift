//
//  AusgabenUITests.swift
//  AusgabenUITests
//
//  Created by Marlow Rischmüller on 13.08.26.
//

import XCTest

final class AusgabenUITests: XCTestCase {

    /// Tab-Beschriftung (deutsch, aus Localizable.xcstrings) und der stabile Accessibility-Identifier
    /// des zugehörigen Platzhalter-Views – unabhängig vom angezeigten Text prüfbar.
    private let bereiche: [(tabTitel: String, platzhalterIdentifier: String)] = [
        ("Übersicht", "platzhalter.uebersicht"),
        ("Ausgaben", "platzhalter.ausgabenliste"),
        ("Erfassung", "platzhalter.erfassung"),
        ("Auswertungen", "platzhalter.auswertungen"),
        ("Verwaltung", "verwaltung.liste"),
    ]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testAlleFuenfBereicheSindErreichbar() throws {
        let app = starteAppNachEinrichtung()

        let tabBar = app.tabBars.firstMatch
        for bereich in bereiche {
            XCTAssertTrue(
                tabBar.buttons[bereich.tabTitel].waitForExistence(timeout: 2),
                "Tab \(bereich.tabTitel) sollte in der Tab-Leiste erreichbar sein."
            )
        }
    }

    @MainActor
    func testErfassungIstDerStandardbereichAufDemIPhone() throws {
        let app = starteAppNachEinrichtung()

        let erfassungTab = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTab.waitForExistence(timeout: 2))
        XCTAssertTrue(
            erfassungTab.isSelected,
            "F-24 verlangt Erfassung (Neue Ausgabe) als Standardansicht auf dem iPhone."
        )
        XCTAssertTrue(
            app.staticTexts["platzhalter.erfassung"].waitForExistence(timeout: 2),
            "Der Erfassung-Platzhalter sollte bereits beim Start ohne weiteren Tab-Wechsel sichtbar sein."
        )
    }

    /// Tippt jeden der fünf Bereiche einzeln an und prüft über den Accessibility-Identifier des
    /// jeweiligen Platzhalter-Views (Verwaltung: die echte Liste seit P4), dass genau der zugehörige und
    /// kein anderer Platzhalter sichtbar ist. Reine Tab-Existenz oder gleichlautende Titeltexte würden
    /// nicht erkennen, wenn versehentlich alle Bereiche denselben Inhalt anzeigen.
    @MainActor
    func testJederBereichZeigtNachAntippenGenauSeinenEigenenInhalt() throws {
        let app = starteAppNachEinrichtung()
        let alleIdentifier = bereiche.map(\.platzhalterIdentifier)

        for bereich in bereiche {
            let tabButton = app.tabBars.buttons[bereich.tabTitel]
            XCTAssertTrue(tabButton.waitForExistence(timeout: 2))
            tabButton.tap()

            XCTAssertTrue(
                app.descendants(matching: .any)[bereich.platzhalterIdentifier].waitForExistence(timeout: 2),
                "Nach Antippen von \(bereich.tabTitel) sollte \(bereich.platzhalterIdentifier) sichtbar sein."
            )

            for andererIdentifier in alleIdentifier where andererIdentifier != bereich.platzhalterIdentifier {
                XCTAssertFalse(
                    app.descendants(matching: .any)[andererIdentifier].exists,
                    "Nach Antippen von \(bereich.tabTitel) darf \(andererIdentifier) nicht sichtbar sein."
                )
            }
        }
    }

    @MainActor
    func testLaunchPerformance() throws {
        measure(metrics: [XCTApplicationLaunchMetric()]) {
            XCUIApplication().launch()
        }
    }
}
