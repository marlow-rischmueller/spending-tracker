//
//  HaendlerLogoUITests.swift
//  AusgabenUITests
//

import UIKit
import XCTest

/// P9.1 Schritt 7: die Logoverwaltung eines Händlers (E-5 bis E-7).
///
/// **Was hier bewusst nicht getan wird.** Der `PhotosPicker` und echte Kneif-/Ziehgesten sind nicht
/// zuverlässig automatisierbar. Statt sie mit Sleeps, Doppel-Taps, privaten APIs oder vorgetäuschten
/// Berechtigungen zu umgehen, ersetzt der eng begrenzte Testhook `UI_TESTS_LOGO_TESTBILD`
/// ausschließlich die **Bildquelle** – gemeinsam mit dem isolierten UI-Test-Speicher. Zuschnitt,
/// Aufbereitung (512er-JPEG, Qualitätskaskade) und `HaendlerLogoSpeicher` laufen unverändert echt.
///
/// Die Gestenbedienung selbst und der ausbleibende Berechtigungsdialog bleiben ausdrücklich die
/// offenen Geräteprüfungen G-1 und G-2.
final class HaendlerLogoUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Testbild

    /// Ein bewusst nicht quadratisches Testbild: Nur so ist der Zuschnitt überhaupt wirksam.
    private func testbildAblegen() throws -> String {
        let groesse = CGSize(width: 900, height: 600)
        let renderer = UIGraphicsImageRenderer(size: groesse)
        let bild = renderer.image { kontext in
            UIColor.systemBlue.setFill()
            kontext.fill(CGRect(origin: .zero, size: groesse))
            UIColor.systemOrange.setFill()
            kontext.fill(CGRect(x: 300, y: 150, width: 300, height: 300))
        }
        let daten = try XCTUnwrap(bild.pngData())
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("logo-testbild-\(UUID().uuidString).png")
        try daten.write(to: url)
        return url.path
    }

    // MARK: - Navigationshilfen

    @MainActor
    private func scrolleBisSichtbar(_ element: XCUIElement, in app: XCUIApplication, maxVersuche: Int = 5) -> Bool {
        for _ in 0..<maxVersuche {
            if element.waitForExistence(timeout: 1) { return true }
            app.swipeUp()
        }
        return element.waitForExistence(timeout: 1)
    }

    @MainActor
    private func oeffneVerwaltung(_ app: XCUIApplication) {
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))
    }

    @MainActor
    private func legeHaendlerAn(name: String, symbol: String?, in app: XCUIApplication) {
        oeffneVerwaltung(app)
        let neuButton = app.buttons["verwaltung.haendler.neu.schaltflaeche"]
        XCTAssertTrue(scrolleBisSichtbar(neuButton, in: app))
        neuButton.tap()

        let nameFeld = app.textFields["stammdaten.formular.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 2))
        nameFeld.tap()
        nameFeld.typeText(name)

        if let symbol {
            let kachel = app.buttons.matching(NSPredicate(format: "label == %@", symbol)).firstMatch
            XCTAssertTrue(kachel.waitForExistence(timeout: 2))
            kachel.tap()
        }
        app.buttons["stammdaten.formular.speichern"].tap()
        XCTAssertTrue(scrolleBisSichtbar(app.element(mitText: name), in: app))
    }

    @MainActor
    private func oeffneHaendler(_ name: String, in app: XCUIApplication) {
        let zeile = app.element(mitText: name)
        XCTAssertTrue(scrolleBisSichtbar(zeile, in: app))
        zeile.tap()
        XCTAssertTrue(app.descendants(matching: .any)["haendler.detail"].waitForExistence(timeout: 3))
    }

    /// Wählt das Testbild und übernimmt den vorgeschlagenen Ausschnitt.
    @MainActor
    private func logoUebernehmen(in app: XCUIApplication) {
        let waehlen = app.buttons["haendler.logo.waehlen.schaltflaeche"]
        XCTAssertTrue(scrolleBisSichtbar(waehlen, in: app), "Die Schaltfläche zur Logoauswahl muss erreichbar sein.")
        waehlen.tap()

        let uebernehmen = app.buttons["haendler.logo.zuschnitt.uebernehmen"]
        XCTAssertTrue(uebernehmen.waitForExistence(timeout: 5), "Der Zuschnitt muss sich öffnen.")
        XCTAssertTrue(
            app.descendants(matching: .any)["haendler.logo.zuschnitt.flaeche"].exists,
            "Der quadratische Zuschnittsrahmen muss sichtbar sein."
        )
        uebernehmen.tap()
    }

    // MARK: - Logo setzen

    @MainActor
    func testLogoWaehlenErsetztDasSymbol() throws {
        let bildpfad = try testbildAblegen()
        let app = starteAppNachEinrichtung(mitLogoTestbild: bildpfad)
        legeHaendlerAn(name: "Edeka", symbol: "cart", in: app)
        oeffneHaendler("Edeka", in: app)
        XCTAssertTrue(app.images["haendler.detail.symbol.cart"].waitForExistence(timeout: 2))

        logoUebernehmen(in: app)

        XCTAssertTrue(
            app.images["haendler.detail.symbol.logo"].waitForExistence(timeout: 5),
            "Nach dem Übernehmen muss die Detailansicht das Logo statt eines Symbols zeigen."
        )
        XCTAssertFalse(
            app.images["haendler.detail.symbol.cart"].exists,
            "I-4: Symbol und Logo dürfen nie gleichzeitig gesetzt sein."
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["haendler.logo.nicht_lesbar"].exists,
            "Ein soeben geschriebenes Logo muss prüfsummenrichtig lesbar sein."
        )
        XCTAssertTrue(
            scrolleBisSichtbar(app.buttons["haendler.logo.entfernen.schaltflaeche"], in: app),
            "Bei vorhandenem Logo muss der Entfernungspfad angeboten werden."
        )
    }

    @MainActor
    func testLogoUeberlebtNamensaenderung() throws {
        let bildpfad = try testbildAblegen()
        let app = starteAppNachEinrichtung(mitLogoTestbild: bildpfad)
        legeHaendlerAn(name: "Rewe", symbol: nil, in: app)
        oeffneHaendler("Rewe", in: app)
        logoUebernehmen(in: app)
        XCTAssertTrue(app.images["haendler.detail.symbol.logo"].waitForExistence(timeout: 5))

        let bearbeiten = app.buttons["haendler.bearbeiten.schaltflaeche"]
        XCTAssertTrue(scrolleBisSichtbar(bearbeiten, in: app))
        bearbeiten.tap()
        let nameFeld = app.textFields["stammdaten.formular.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 2))
        nameFeld.tap()
        nameFeld.typeText(" Markt")
        app.buttons["stammdaten.formular.speichern"].tap()

        XCTAssertTrue(
            app.images["haendler.detail.symbol.logo"].waitForExistence(timeout: 5),
            "Eine bloße Namensänderung darf weder Deskriptor noch Logodatei anfassen."
        )
        XCTAssertFalse(app.descendants(matching: .any)["haendler.logo.nicht_lesbar"].exists)
    }

    // MARK: - Abbrechen

    @MainActor
    func testAbbrechenImZuschnittLaesstDenZustandUnveraendert() throws {
        let bildpfad = try testbildAblegen()
        let app = starteAppNachEinrichtung(mitLogoTestbild: bildpfad)
        legeHaendlerAn(name: "Aldi", symbol: "cart", in: app)
        oeffneHaendler("Aldi", in: app)

        let waehlen = app.buttons["haendler.logo.waehlen.schaltflaeche"]
        XCTAssertTrue(scrolleBisSichtbar(waehlen, in: app))
        waehlen.tap()
        let abbrechen = app.buttons["haendler.logo.zuschnitt.abbrechen"]
        XCTAssertTrue(abbrechen.waitForExistence(timeout: 5))
        abbrechen.tap()

        XCTAssertTrue(
            app.images["haendler.detail.symbol.cart"].waitForExistence(timeout: 3),
            "Nach dem Abbrechen muss das bisherige Symbol unverändert erhalten sein."
        )
        XCTAssertFalse(
            app.images["haendler.detail.symbol.logo"].exists,
            "Ein abgebrochener Zuschnitt darf kein Logo hinterlassen."
        )
        XCTAssertFalse(
            app.buttons["haendler.logo.entfernen.schaltflaeche"].exists,
            "Ohne Logo darf kein Entfernungspfad erscheinen – es entstand kein Deskriptor."
        )
    }

    // MARK: - Entfernen und Symbolauswahl wieder freigeben

    @MainActor
    func testLogoEntfernenGibtDieSymbolauswahlWiederFrei() throws {
        let bildpfad = try testbildAblegen()
        let app = starteAppNachEinrichtung(mitLogoTestbild: bildpfad)
        legeHaendlerAn(name: "Lidl", symbol: nil, in: app)
        oeffneHaendler("Lidl", in: app)
        logoUebernehmen(in: app)
        XCTAssertTrue(app.images["haendler.detail.symbol.logo"].waitForExistence(timeout: 5))

        // Solange ein Logo gesetzt ist, sperrt das Formular die Symbolauswahl (Schritt-6-Zustand).
        let bearbeiten = app.buttons["haendler.bearbeiten.schaltflaeche"]
        XCTAssertTrue(scrolleBisSichtbar(bearbeiten, in: app))
        bearbeiten.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["haendler.formular.symbol.logo_vorhanden.hinweis"]
                .waitForExistence(timeout: 3),
            "Bei vorhandenem Logo zeigt das Formular den Hinweis statt des Symbolgitters."
        )
        // Das Bearbeiten-Formular trägt auf „Abbrechen" keine eigene Kennung (Bestand aus Schritt 6);
        // adressiert wird deshalb über die Beschriftung in der Navigationsleiste des Sheets.
        app.navigationBars.buttons["Abbrechen"].firstMatch.tap()

        let entfernen = app.buttons["haendler.logo.entfernen.schaltflaeche"]
        XCTAssertTrue(scrolleBisSichtbar(entfernen, in: app))
        entfernen.tap()

        XCTAssertTrue(
            app.images["haendler.detail.symbol.storefront"].waitForExistence(timeout: 5),
            "Ohne Logo und ohne Symbol gilt das feste Ersatzsymbol (E-7 Stufe 3)."
        )
        XCTAssertFalse(app.buttons["haendler.logo.entfernen.schaltflaeche"].exists)

        // Jetzt ist die Symbolauswahl wieder frei – genau der in Schritt 6 vorgemerkte Auflösungsweg.
        let bearbeitenErneut = app.buttons["haendler.bearbeiten.schaltflaeche"]
        XCTAssertTrue(scrolleBisSichtbar(bearbeitenErneut, in: app))
        bearbeitenErneut.tap()
        XCTAssertFalse(
            app.descendants(matching: .any)["haendler.formular.symbol.logo_vorhanden.hinweis"].exists,
            "Nach dem Entfernen darf der Sperrhinweis nicht mehr erscheinen."
        )
        let kachel = app.buttons.matching(NSPredicate(format: "label == %@", "house")).firstMatch
        XCTAssertTrue(kachel.waitForExistence(timeout: 3))
        kachel.tap()
        app.buttons["stammdaten.formular.speichern"].tap()

        XCTAssertTrue(
            app.images["haendler.detail.symbol.house"].waitForExistence(timeout: 5),
            "Nach dem Entfernen des Logos muss sich wieder ein Symbol wählen lassen."
        )
    }

    // MARK: - Verwaltungsliste

    @MainActor
    func testVerwaltungslisteZeigtDenHaendlerNachDemLogoWechselWeiterhin() throws {
        let bildpfad = try testbildAblegen()
        let app = starteAppNachEinrichtung(mitLogoTestbild: bildpfad)
        legeHaendlerAn(name: "Penny", symbol: "cart", in: app)
        oeffneHaendler("Penny", in: app)
        logoUebernehmen(in: app)
        XCTAssertTrue(app.images["haendler.detail.symbol.logo"].waitForExistence(timeout: 5))

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))

        XCTAssertTrue(
            scrolleBisSichtbar(app.element(mitText: "Penny"), in: app),
            "Der Händler muss in der Verwaltungsliste weiterhin über seinen Namen auffindbar sein."
        )
    }
}
