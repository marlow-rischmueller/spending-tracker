//
//  VerwaltungUITests.swift
//  AusgabenUITests
//

import XCTest

/// UI-Tests für die Stammdatenverwaltung (F-06, F-07, F-08, `VerwaltungAnsicht`).
final class VerwaltungUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func oeffneVerwaltung() -> XCUIApplication {
        let app = starteAppNachEinrichtung()
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))
        return app
    }

    @MainActor
    func testStandardkategorienSindInDerVerwaltungSichtbar() throws {
        let app = oeffneVerwaltung()

        XCTAssertTrue(app.element(mitText: "Sonstiges").waitForExistence(timeout: 3))
        XCTAssertTrue(app.element(mitText: "Lebensmittel").exists)
        XCTAssertTrue(app.element(mitText: "Wohnen").exists)
    }

    @MainActor
    func testNeueKategorieKannAngelegtWerden() throws {
        let app = oeffneVerwaltung()

        app.buttons["verwaltung.kategorie.neu.schaltflaeche"].tap()

        let nameFeld = app.textFields["stammdaten.formular.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 2))
        nameFeld.tap()
        nameFeld.typeText("Testkategorie")

        app.buttons["stammdaten.formular.speichern"].tap()

        XCTAssertTrue(
            app.element(mitText: "Testkategorie").waitForExistence(timeout: 3),
            "Eine neu angelegte Kategorie muss unmittelbar in der Liste erscheinen."
        )
    }

    @MainActor
    func testNeueZahlungsquelleKannAngelegtWerden() throws {
        let app = oeffneVerwaltung()

        app.buttons["verwaltung.zahlungsquelle.neu.schaltflaeche"].tap()

        let nameFeld = app.textFields["stammdaten.formular.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 2))
        nameFeld.tap()
        nameFeld.typeText("Bargeld")

        app.buttons["stammdaten.formular.speichern"].tap()

        // Seit P9.1 Schritt 5 existiert „Bar" bereits als zusätzliche Zeile vor der hier neu
        // angelegten Quelle – Scroll-Ausweich gegen den dokumentierten Fallstrick „Lists sind lazy"
        // (`docs/testing/README.md`), analog `StandardZahlungsquelleUITests`.
        XCTAssertTrue(
            scrolleBisSichtbar(app.element(mitText: "Bargeld"), in: app),
            "Eine neu angelegte Zahlungsquelle muss unmittelbar in der Liste erscheinen."
        )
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

    /// F-07: „Sonstiges“ darf nicht archivierbar sein – die Verwaltung darf für diese Kategorie keine
    /// Archivieren-Schaltfläche anbieten.
    @MainActor
    func testSonstigesKannNichtArchiviertWerden() throws {
        let app = oeffneVerwaltung()

        app.element(mitText: "Sonstiges").tap()
        XCTAssertTrue(app.descendants(matching: .any)["kategorie.detail"].waitForExistence(timeout: 3))

        XCTAssertFalse(app.buttons["kategorie.archivieren.schaltflaeche"].exists)
    }

    /// F-04: Anheften einer Kategorie in der Verwaltung muss sich unmittelbar in der Reihenfolge der
    /// Schnellkategorien der Erfassung niederschlagen. „Sonstiges“ eignet sich als Testkategorie, weil
    /// sie mit der höchsten `sortierung` (F-01: an letzter Stelle der neun Standardkategorien) bei
    /// einem frischen, ungenutzten Bestand garantiert **nicht** unter den ersten
    /// `Schnellkategorien.standardMaxAnzahl` (8) liegt (`Schnellkategorien.auswahl(...)`) – taucht sie
    /// nach dem Anheften in der Erfassung auf, kann das nur am Anheften liegen, nicht an ohnehin
    /// hoher Nutzungshäufigkeit oder Sortierung.
    @MainActor
    func testAnheftenBringtKategorieInDieSchnellkategorienDerErfassung() throws {
        let app = oeffneVerwaltung()

        app.element(mitText: "Sonstiges").tap()
        XCTAssertTrue(app.descendants(matching: .any)["kategorie.detail"].waitForExistence(timeout: 3))

        let anheften = app.buttons["kategorie.anheften.schaltflaeche"]
        XCTAssertTrue(anheften.waitForExistence(timeout: 2))
        anheften.tap()

        let erfassungTab = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTab.waitForExistence(timeout: 2))
        erfassungTab.tap()

        XCTAssertTrue(
            app.element(mitText: "Sonstiges").waitForExistence(timeout: 3),
            "Eine angeheftete Kategorie muss unmittelbar unter den Schnellkategorien der Erfassung erscheinen, "
                + "auch ohne App-Neustart."
        )
    }

    /// F-06: Eine archivierte Kategorie bleibt in der Verwaltung sichtbar (hier gilt das Vorgabeverhalten
    /// „alles anzeigen“), verschwindet aber, sobald „Nur aktive anzeigen“ aktiviert wird.
    @MainActor
    func testArchivierteKategorieWirdDurchNurAktiveAnzeigenAusgeblendet() throws {
        let app = oeffneVerwaltung()

        app.element(mitText: "Freizeit").tap()
        XCTAssertTrue(app.descendants(matching: .any)["kategorie.detail"].waitForExistence(timeout: 3))

        let archivieren = app.buttons["kategorie.archivieren.schaltflaeche"]
        XCTAssertTrue(archivieren.waitForExistence(timeout: 2))
        archivieren.tap()

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))
        XCTAssertTrue(
            app.element(mitText: "Freizeit").waitForExistence(timeout: 2),
            "Archivierte Kategorien bleiben in der Verwaltung standardmäßig sichtbar."
        )

        // `.toggleStyle(.button)` bildet sich in der Accessibility-Hierarchie als `Switch`, nicht als
        // `Button` ab – per Diagnose der Elementbaum-Ausgabe (`app.debugDescription`) ermittelt.
        let nurAktiveAnzeigen = app.switches["verwaltung.nur_aktive_anzeigen"]
        XCTAssertTrue(nurAktiveAnzeigen.waitForExistence(timeout: 3))
        nurAktiveAnzeigen.tap()

        XCTAssertFalse(
            app.element(mitText: "Freizeit").waitForExistence(timeout: 2),
            "„Nur aktive anzeigen“ muss archivierte Kategorien ausblenden."
        )
    }
}
