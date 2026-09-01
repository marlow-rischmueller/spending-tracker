//
//  AusgabenUITests.swift
//  AusgabenUITests
//
//  Created by Marlow Rischmüller on 13.08.26.
//

import XCTest

final class AusgabenUITests: XCTestCase {

    /// Tab-Beschriftung (deutsch, aus Localizable.xcstrings) und der stabile Accessibility-Identifier
    /// des zugehörigen Bereichsinhalts – unabhängig vom angezeigten Text prüfbar. „Übersicht“ zeigt
    /// seit P9 die echte Monatsübersicht, identifiziert über die äußere Liste (`uebersicht.ansicht`,
    /// analog `verwaltung.liste`), nicht über einen Leerzustand – anders als „Ausgaben“ ist die
    /// Übersicht auch bei fehlenden Daten (Gesamtsumme 0 €, Anzahl 0) sichtbar strukturiert statt
    /// leer. „Ausgaben“ zeigt nach einem frischen Start ohne Ausgaben den Leerzustand
    /// (`ausgabenliste.leer`), seit P5 kein Platzhalter mehr; „Erfassung“ zeigt seit P5 die echte
    /// Schnellerfassung – identifiziert über das Betragsfeld (`erfassung.betrag`), nicht über einen
    /// Identifier auf dem umgebenden `VStack`: Ein `.accessibilityIdentifier(...)` auf einem
    /// `VStack`-Container überschreibt dort die Identifier mehrerer Kindelemente (u. a. TextField und
    /// Button), anders als bei einem `List`/`Form`-Container (z. B. `einrichtung.ansicht`), dessen
    /// Zeilen eigene, unabhängige Accessibility-Elemente bleiben (per `app.debugDescription`
    /// verifiziert). „Auswertungen“ zeigt seit P9 Schritt 3 den echten Auswertungsbildschirm,
    /// identifiziert über die äußere Liste (`auswertungen.ansicht`), analog „Übersicht“ auch bei
    /// fehlenden Daten strukturiert sichtbar statt leer.
    private let bereiche: [(tabTitel: String, platzhalterIdentifier: String)] = [
        ("Übersicht", "uebersicht.ansicht"),
        ("Ausgaben", "ausgabenliste.leer"),
        ("Erfassung", "erfassung.betrag"),
        ("Auswertungen", "auswertungen.ansicht"),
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
            app.descendants(matching: .any)["erfassung.betrag"].waitForExistence(timeout: 2),
            "Die Erfassung sollte bereits beim Start ohne weiteren Tab-Wechsel sichtbar sein."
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
