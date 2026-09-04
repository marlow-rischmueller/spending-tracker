//
//  AppStartUITests.swift
//  AusgabenUITests
//

import XCTest

/// UI-Tests für den automatischen App-Start ohne Einrichtungsbildschirm (F-01, P9.1 Schritt 5) –
/// ersetzt die entfallenen `EinrichtungUITests`.
final class AppStartUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Prüft, dass unter den **materialisierten** Zeilen der Verwaltungsliste genau eine
    /// Zahlungsquellen-Zeile mit dem Namen „Bar“ existiert und genau diese Zeile die
    /// Standardkennzeichnung trägt. `StammdatenZeile` kombiniert Name und „Standard“-Badge zu einem
    /// einzigen Zeilenlabel „Bar, Standard“ (SwiftUI-Accessibility-Kombination auf dem Zeilen-`Button`,
    /// per `app.debugDescription` verifiziert). Eine zusätzliche, unmarkierte „Bar“-Zeile (Label exakt
    /// „Bar“ ohne Zusatz) lässt den zweiten Nachweis scheitern. Bewusste Grenze: SwiftUI `List`
    /// materialisiert nur sichtbare Zeilen („Lists sind lazy", `docs/testing/README.md`) – eine
    /// Dublette außerhalb des Viewports würde dieser Nachweis nicht erfassen. In beiden Aufrufstellen
    /// ist „Bar“ zu diesem Zeitpunkt die einzige bzw. erste Zahlungsquelle und damit sicher gerendert.
    @MainActor
    private func pruefeGenauEineMarkierteBarZeile(in app: XCUIApplication) {
        let markiert = app.buttons.matching(NSPredicate(format: "label == %@", "Bar, Standard"))
        let unmarkiert = app.buttons.matching(NSPredicate(format: "label == %@", "Bar"))
        XCTAssertEqual(
            markiert.count, 1,
            "Es muss genau eine als Standard markierte Zahlungsquellen-Zeile „Bar“ geben."
        )
        XCTAssertEqual(
            unmarkiert.count, 0,
            "Es darf keine zusätzliche, unmarkierte Zahlungsquellen-Zeile „Bar“ geben."
        )
    }

    // MARK: - T-36

    /// Frischer Start ohne Einrichtungsbildschirm: Tab-Leiste erscheint direkt, Standardkategorien
    /// existieren, und genau eine Zahlungsquellen-Zeile „Bar“ ist als Standard gekennzeichnet.
    @MainActor
    func testFrischerStartOhneEinrichtungsbildschirmMitBarAlsStandard() throws {
        let app = starteAppFrisch()

        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(
            verwaltungTab.waitForExistence(timeout: 3),
            "Die Tab-Leiste muss ohne jeden Einrichtungsbildschirm direkt erscheinen."
        )
        verwaltungTab.tap()

        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))
        XCTAssertTrue(
            app.element(mitText: "Sonstiges").waitForExistence(timeout: 2),
            "Die Standardkategorien müssen automatisch angelegt sein."
        )
        XCTAssertTrue(app.element(mitText: "Lebensmittel").exists)

        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label == %@", "Bar, Standard")).firstMatch
                .waitForExistence(timeout: 2),
            "Die Zahlungsquelle „Bar“ muss automatisch angelegt und als Standard gekennzeichnet sein."
        )
        pruefeGenauEineMarkierteBarZeile(in: app)
    }

    // MARK: - Fehler → Retry → sichtbarer Erfolgszustand

    /// Belegt ausschließlich den sichtbaren Fehler-/Retry-Ablauf: Der erste Einrichtungsversuch
    /// schlägt einmalig fehl – der injizierte Testfehler löst **nach** der bereits erfolgreich
    /// abgeschlossenen Ersteinrichtung aus, unmittelbar vor der Veröffentlichung
    /// (`AusgabenApp.wirfUITestFehlerFallsAngefordert(...)`). Ein einzelner Tipp auf „Erneut
    /// versuchen“ muss danach zum sichtbar erfolgreichen Start führen: Tab-Leiste erscheint, genau
    /// eine Zahlungsquellen-Zeile „Bar“ ist als Standard gekennzeichnet.
    @MainActor
    func testEinmaligerFehlerZeigtFehlerzustandUndRetryFuehrtZuSichtbarErfolgreichemStart() throws {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TESTS_IN_MEMORY_SPEICHER"] = "1"
        app.launchEnvironment["UI_TESTS_AUTOFOKUS_DEAKTIVIERT"] = "1"
        app.launchEnvironment["UI_TESTS_ERSTVERSUCH_EINRICHTUNG_SCHLAEGT_FEHL"] = "1"
        app.launch()

        let fehleransicht = app.descendants(matching: .any)["initialisierung.fehler"]
        XCTAssertTrue(
            fehleransicht.waitForExistence(timeout: 3),
            "Der erste, absichtlich fehlgeschlagene Versuch muss den Fehlerzustand zeigen."
        )
        let erneutVersuchen = app.buttons["initialisierung.erneut_versuchen"]
        XCTAssertTrue(erneutVersuchen.waitForExistence(timeout: 2))
        erneutVersuchen.tap()

        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(
            verwaltungTab.waitForExistence(timeout: 3),
            "Nach genau einem Retry-Tipp muss der Start gelingen und die Tab-Leiste erscheinen."
        )
        verwaltungTab.tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))

        XCTAssertTrue(
            app.buttons.matching(NSPredicate(format: "label == %@", "Bar, Standard")).firstMatch
                .waitForExistence(timeout: 2),
            "Nach dem Retry muss „Bar“ vorhanden und als Standard gekennzeichnet sein."
        )
        pruefeGenauEineMarkierteBarZeile(in: app)
    }
}
