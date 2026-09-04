//
//  HaendlerUITests.swift
//  AusgabenUITests
//

import XCTest

/// Gezielte UI-Tests zur Händlerverwaltung ohne Logo (P9.1 Schritt 6, F-05): Anlegen/Bearbeiten,
/// Standardkategorie setzen/ändern/entfernen, Symbol wählen/ändern, Archivieren/Entarchivieren,
/// Validierung sowie der UI-seitige Nachweis zu T-38 (Standardkategorie-Änderung lässt eine
/// bestehende Ausgabe unverändert). Domänen-/Persistenzebene deckt `HaendlerTests`,
/// `HaendlerRepositoryVertragsTests` und `HaendlerRepositoryPersistenzTests` ab.
final class HaendlerUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Vorbereitung

    @MainActor
    private func oeffneVerwaltung(_ app: XCUIApplication) {
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))
    }

    /// Sucht `element`, scrollt bei Bedarf mehrfach nach oben – Ausweich gegen den dokumentierten
    /// Fallstrick „Lists sind lazy" (`docs/testing/README.md`), analog den übrigen UI-Testklassen.
    @MainActor
    private func scrolleBisSichtbar(_ element: XCUIElement, in app: XCUIApplication, maxVersuche: Int = 4) -> Bool {
        for _ in 0..<maxVersuche {
            if element.waitForExistence(timeout: 1) { return true }
            app.swipeUp()
        }
        return element.waitForExistence(timeout: 1)
    }

    /// Legt über das Formular einen Händler an. `standardkategorie` und `symbol` bleiben `nil`, wenn
    /// nicht gebraucht – das Formular startet mit „Keine" Standardkategorie und ohne Symbol vorbelegt.
    @MainActor
    private func legeHaendlerAn(
        name: String, standardkategorie: String? = nil, symbol: String? = nil, in app: XCUIApplication
    ) {
        oeffneVerwaltung(app)
        let neuButton = app.buttons["verwaltung.haendler.neu.schaltflaeche"]
        XCTAssertTrue(scrolleBisSichtbar(neuButton, in: app))
        neuButton.tap()

        let nameFeld = app.textFields["stammdaten.formular.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 2))
        nameFeld.tap()
        nameFeld.typeText(name)

        if let symbol {
            symbolKachelWaehlen(symbol, in: app)
        }
        if let standardkategorie {
            standardkategorieWaehlen(standardkategorie, in: app)
        }

        app.buttons["stammdaten.formular.speichern"].tap()
        XCTAssertTrue(scrolleBisSichtbar(app.element(mitText: name), in: app))
    }

    @MainActor
    private func symbolKachelWaehlen(_ symbol: String, in app: XCUIApplication) {
        let kachel = app.buttons.matching(NSPredicate(format: "label == %@", symbol)).firstMatch
        XCTAssertTrue(kachel.waitForExistence(timeout: 2))
        kachel.tap()
    }

    /// Die Standardkategorie-Auswahl (`.pickerStyle(.inline)`) zeigt alle Optionen direkt als Zeilen
    /// im Formular, ohne separate Auswahlbildschirm – gewählt wird direkt über den sichtbaren Namen.
    /// `HaendlerDetailAnsicht` lädt die Kategorienliste für dieses Formular über einen eigenen,
    /// asynchronen Repository-Aufruf (`kategorienLaden()`) nach – kurz nach dem Öffnen des
    /// Bearbeiten-Formulars kann dieser Ladevorgang noch laufen, sodass zunächst nur „Keine"
    /// sichtbar ist. Ein großzügiges `waitForExistence` auf die konkrete Zielzeile wartet diesen
    /// Ladevorgang ab, statt ihn mit einem Sleep zu umgehen.
    @MainActor
    private func standardkategorieWaehlen(_ name: String, in app: XCUIApplication) {
        let eintrag = app.element(mitText: name)
        XCTAssertTrue(
            eintrag.waitForExistence(timeout: 5) || scrolleBisSichtbar(eintrag, in: app),
            "Die Standardkategorie „\(name)“ muss auswählbar sein."
        )
        eintrag.tap()
    }

    @MainActor
    private func oeffneHaendler(_ name: String, in app: XCUIApplication) {
        let zeile = app.element(mitText: name)
        XCTAssertTrue(scrolleBisSichtbar(zeile, in: app))
        zeile.tap()
        XCTAssertTrue(app.descendants(matching: .any)["haendler.detail"].waitForExistence(timeout: 3))
    }

    @MainActor
    private func zurueckZurVerwaltungsliste(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))
    }

    /// Das konkrete, per Kennung adressierte Standardkategorie-Feld der Detailansicht – bewusst statt
    /// einer app-weiten Textsuche, die auf demselben Bildschirm z. B. auch den Namen des Händlers
    /// selbst treffen könnte.
    @MainActor
    private func standardkategorieAnzeige(in app: XCUIApplication) -> XCUIElement {
        let element = app.descendants(matching: .any)["haendler.detail.standardkategorie"]
        XCTAssertTrue(element.waitForExistence(timeout: 3))
        return element
    }

    // MARK: - Anlegen

    @MainActor
    func testHaendlerAnlegenOhneStandardkategorie() throws {
        let app = starteAppNachEinrichtung()
        legeHaendlerAn(name: "Rewe", in: app)

        oeffneHaendler("Rewe", in: app)
        XCTAssertTrue(
            standardkategorieAnzeige(in: app).label.contains("Keine"),
            "Ohne gewählte Standardkategorie muss die Detailansicht „Keine“ zeigen."
        )
    }

    @MainActor
    func testHaendlerAnlegenMitStandardkategorieUndSymbol() throws {
        let app = starteAppNachEinrichtung()
        legeHaendlerAn(name: "Edeka", standardkategorie: "Lebensmittel", symbol: "cart", in: app)

        oeffneHaendler("Edeka", in: app)
        XCTAssertTrue(
            standardkategorieAnzeige(in: app).label.contains("Lebensmittel"),
            "Die beim Anlegen gewählte Standardkategorie muss in der Detailansicht erscheinen."
        )
        XCTAssertTrue(
            app.images["haendler.detail.symbol.cart"].waitForExistence(timeout: 2),
            "Das beim Anlegen gewählte Symbol muss in der Detailansicht erscheinen."
        )
    }

    // MARK: - Standardkategorie ändern/entfernen

    @MainActor
    func testStandardkategorieAendernUndEntfernen() throws {
        let app = starteAppNachEinrichtung()
        legeHaendlerAn(name: "Edeka", standardkategorie: "Lebensmittel", in: app)
        oeffneHaendler("Edeka", in: app)

        app.buttons["haendler.bearbeiten.schaltflaeche"].tap()
        let nameFeldBearbeiten = app.textFields["stammdaten.formular.name"]
        XCTAssertTrue(nameFeldBearbeiten.waitForExistence(timeout: 2))
        standardkategorieWaehlen("Freizeit", in: app)
        app.buttons["stammdaten.formular.speichern"].tap()

        let nachAenderung = standardkategorieAnzeige(in: app)
        XCTAssertTrue(
            nachAenderung.label.contains("Freizeit"),
            "Nach dem Ändern muss die Detailansicht die neue Standardkategorie zeigen."
        )
        XCTAssertFalse(
            nachAenderung.label.contains("Lebensmittel"),
            "Die vorherige Standardkategorie darf nach dem Wechsel nicht mehr angezeigt werden."
        )

        app.buttons["haendler.bearbeiten.schaltflaeche"].tap()
        XCTAssertTrue(app.textFields["stammdaten.formular.name"].waitForExistence(timeout: 2))
        standardkategorieWaehlen("Keine", in: app)
        app.buttons["stammdaten.formular.speichern"].tap()

        XCTAssertTrue(
            standardkategorieAnzeige(in: app).label.contains("Keine"),
            "Nach dem Entfernen muss die Detailansicht wieder „Keine“ zeigen."
        )
    }

    // MARK: - Symbol wählen/ändern

    @MainActor
    func testSymbolWaehlenUndAendern() throws {
        let app = starteAppNachEinrichtung()
        legeHaendlerAn(name: "Edeka", symbol: "cart", in: app)
        oeffneHaendler("Edeka", in: app)
        XCTAssertTrue(app.images["haendler.detail.symbol.cart"].waitForExistence(timeout: 2))

        app.buttons["haendler.bearbeiten.schaltflaeche"].tap()
        XCTAssertTrue(app.textFields["stammdaten.formular.name"].waitForExistence(timeout: 2))
        symbolKachelWaehlen("house", in: app)
        app.buttons["stammdaten.formular.speichern"].tap()

        XCTAssertTrue(
            app.images["haendler.detail.symbol.house"].waitForExistence(timeout: 3),
            "Nach dem Ändern muss die Detailansicht das neue Symbol zeigen."
        )
        XCTAssertFalse(
            app.images["haendler.detail.symbol.cart"].exists,
            "Das vorherige Symbol darf nach dem Wechsel nicht mehr angezeigt werden."
        )
    }

    // MARK: - Archivieren/Entarchivieren

    @MainActor
    func testArchivierenUndEntarchivieren() throws {
        let app = starteAppNachEinrichtung()
        legeHaendlerAn(name: "Rewe", in: app)
        oeffneHaendler("Rewe", in: app)

        app.buttons["haendler.archivieren.schaltflaeche"].tap()
        XCTAssertTrue(
            app.buttons["haendler.archivieren.schaltflaeche"].waitForExistence(timeout: 2)
        )
        zurueckZurVerwaltungsliste(app)

        XCTAssertTrue(
            scrolleBisSichtbar(app.element(dasEnthaelt: "Archiviert"), in: app),
            "Ein archivierter Händler muss in der Verwaltungsliste als solcher gekennzeichnet sein."
        )

        // „Nur aktive anzeigen": Der archivierte Händler verschwindet, taucht nach dem Entarchivieren
        // aber wieder auf.
        let nurAktivToggle = app.switches["verwaltung.nur_aktive_anzeigen"]
        XCTAssertTrue(nurAktivToggle.waitForExistence(timeout: 2))
        nurAktivToggle.tap()
        XCTAssertFalse(
            app.element(mitText: "Rewe").exists,
            "Bei „nur aktive anzeigen“ darf ein archivierter Händler nicht mehr erscheinen."
        )

        nurAktivToggle.tap()
        oeffneHaendler("Rewe", in: app)
        app.buttons["haendler.archivieren.schaltflaeche"].tap()
        XCTAssertTrue(app.buttons["haendler.archivieren.schaltflaeche"].waitForExistence(timeout: 2))
        zurueckZurVerwaltungsliste(app)
        XCTAssertFalse(
            app.element(dasEnthaelt: "Archiviert").exists,
            "Nach dem Entarchivieren darf keine Archiviert-Kennzeichnung mehr erscheinen."
        )
    }

    // MARK: - Abbrechen und Validierung

    @MainActor
    func testAbbrechenImFormularLaesstZustandUnveraendert() throws {
        let app = starteAppNachEinrichtung()
        oeffneVerwaltung(app)
        let neuButton = app.buttons["verwaltung.haendler.neu.schaltflaeche"]
        XCTAssertTrue(scrolleBisSichtbar(neuButton, in: app))
        neuButton.tap()

        let nameFeld = app.textFields["stammdaten.formular.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 2))
        nameFeld.tap()
        nameFeld.typeText("Verworfen")

        let abbrechen = app.navigationBars.buttons["Abbrechen"]
        XCTAssertTrue(abbrechen.waitForExistence(timeout: 2))
        abbrechen.tap()

        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))
        XCTAssertFalse(
            app.element(mitText: "Verworfen").exists,
            "Ein abgebrochenes Formular darf keinen Händler anlegen."
        )
    }

    @MainActor
    func testLeererNameVerhindertSpeichern() throws {
        let app = starteAppNachEinrichtung()
        oeffneVerwaltung(app)
        let neuButton = app.buttons["verwaltung.haendler.neu.schaltflaeche"]
        XCTAssertTrue(scrolleBisSichtbar(neuButton, in: app))
        neuButton.tap()

        XCTAssertTrue(app.textFields["stammdaten.formular.name"].waitForExistence(timeout: 2))
        XCTAssertFalse(
            app.buttons["stammdaten.formular.speichern"].isEnabled,
            "Ohne Namen darf „Speichern“ nicht nutzbar sein."
        )
    }

    // MARK: - T-38: Standardkategorie-Änderung lässt bestehende Ausgabe unverändert (I-1)

    /// UI-seitiger Nachweis zu T-38, ergänzend zur strengeren, Metadaten-vollständigen
    /// Persistenzprüfung `HaendlerStandardkategorieUndLogoPersistenzTests.testStandardkategorieAendernLaesstAusgabenUnveraendert`
    /// (T-14, identischer fachlicher Sachverhalt): Eine Ausgabe wird mit einer expliziten Kategorie
    /// und einem neuen Händler erfasst; danach ändert die Verwaltung die Standardkategorie dieses
    /// Händlers. Die bestehende Ausgabe muss über die tatsächliche Bearbeiten-Oberfläche weiterhin
    /// ihre ursprüngliche Kategorie zeigen.
    @MainActor
    func testHaendlerStandardkategorieAendernLaesstBestehendeAusgabeUnveraendert() throws {
        let app = starteAppNachEinrichtung()

        let erfassungTab = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTab.waitForExistence(timeout: 3))
        erfassungTab.tap()
        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("9,99")
        app.buttons["erfassung.weitere_details"].tap()

        let kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()
        app.element(mitText: "Lebensmittel").tap()

        let haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        haendlerFeld.tap()
        haendlerFeld.typeText("Netto")
        app.buttons["erfassung.detail.speichern"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2))

        // Standardkategorie des soeben per Freitext angelegten Händlers „Netto" setzen.
        oeffneVerwaltung(app)
        oeffneHaendler("Netto", in: app)
        app.buttons["haendler.bearbeiten.schaltflaeche"].tap()
        XCTAssertTrue(app.textFields["stammdaten.formular.name"].waitForExistence(timeout: 2))
        standardkategorieWaehlen("Freizeit", in: app)
        app.buttons["stammdaten.formular.speichern"].tap()
        XCTAssertTrue(app.element(dasEnthaelt: "Freizeit").waitForExistence(timeout: 3))

        // Die bestehende Ausgabe erneut öffnen: Ihre Kategorie muss unverändert „Lebensmittel" sein.
        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()
        let zeile = app.descendants(matching: .any)["ausgabenliste.zeile"]
        XCTAssertTrue(zeile.waitForExistence(timeout: 3))
        zeile.tap()

        let kategoriePickerNachher = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePickerNachher.waitForExistence(timeout: 3))
        // Anders als bei der Zahlungsquelle (deren gewählter Wert direkt ins kombinierte Label
        // einfließt, „Zahlungsquelle, Bar") hängt SwiftUI den aktuell gewählten Kategorienamen bei
        // dieser mit `Label(_:systemImage:)` gebauten Picker-Reihe als eigenständiges
        // `StaticText`-Kind unter das Picker-Element, statt ihn ins eigene Label/Value zu
        // übernehmen – auf `.staticTexts` DIESES Elements beschränkt, nicht app-weit, um die
        // dahinterliegende, im selben NavigationStack noch vorhandene Listenzeile nicht versehentlich
        // mitzutreffen.
        XCTAssertTrue(
            kategoriePickerNachher.staticTexts["Lebensmittel"].waitForExistence(timeout: 2),
            "Eine Änderung der Händler-Standardkategorie darf die Kategorie einer bereits gespeicherten "
                + "Ausgabe nicht verändern (I-1) – die Kategoriezeile muss weiterhin „Lebensmittel“ zeigen."
        )
    }
}
