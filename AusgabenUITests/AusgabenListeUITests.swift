//
//  AusgabenListeUITests.swift
//  AusgabenUITests
//

import XCTest

/// UI-Tests für die Ausgabenliste und das Bearbeiten bestehender Ausgaben (F-09, `AusgabenListeAnsicht`).
final class AusgabenListeUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Erfasst über die Schnellerfassung eine Ausgabe mit gegebenem Betrag und Kategorie, damit die
    /// eigentlichen Listen-/Bearbeiten-Tests einen vorhandenen Datensatz voraussetzen können.
    @MainActor
    private func erfasseSchnellAusgabe(betrag: String, kategorie: String, in app: XCUIApplication) {
        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText(betrag)
        let kategorieElement = app.element(mitText: kategorie)
        XCTAssertTrue(kategorieElement.waitForExistence(timeout: 2))
        kategorieElement.tap()
        // Wartet, bis die Rückgängig-Meldung erscheint – erst dann ist die Ausgabe sicher gespeichert.
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2))
    }

    /// Ersetzt den gesamten Inhalt eines Textfelds durch Löschen (Backspace je vorhandenem Zeichen) und
    /// anschließendes Tippen von `text` – SwiftUI-`TextField`s bieten in XCUITest keine eingebaute
    /// „alles auswählen und ersetzen“-Aktion.
    @MainActor
    private func ersetzeInhalt(von feld: XCUIElement, mit text: String) {
        feld.tap()
        if let bisheriger = feld.value as? String, !bisheriger.isEmpty {
            feld.typeText(String(repeating: "\u{8}", count: bisheriger.count))
        }
        feld.typeText(text)
    }

    @MainActor
    private func oeffneAusgabenliste(_ app: XCUIApplication) {
        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()
    }

    @MainActor
    func testBearbeitenEinerAusgabeAktualisiertDenBetrag() throws {
        let app = starteAppNachEinrichtung()
        erfasseSchnellAusgabe(betrag: "10,00", kategorie: "Lebensmittel", in: app)

        oeffneAusgabenliste(app)
        let zeile = app.descendants(matching: .any)["ausgabenliste.zeile"]
        XCTAssertTrue(zeile.waitForExistence(timeout: 3))
        zeile.tap()

        let betragFeld = app.textFields["erfassung.detail.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        ersetzeInhalt(von: betragFeld, mit: "20,00")

        app.buttons["erfassung.detail.speichern"].tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "20,00").waitForExistence(timeout: 3),
            "Nach dem Bearbeiten muss der aktualisierte Betrag in der Liste erscheinen."
        )
        XCTAssertFalse(app.element(dasEnthaelt: "10,00").exists, "Der alte Betrag darf nicht mehr angezeigt werden.")
    }

    @MainActor
    func testRueckgaengigNachBearbeitenStelltDenVorherigenBetragWiederHer() throws {
        let app = starteAppNachEinrichtung()
        erfasseSchnellAusgabe(betrag: "10,00", kategorie: "Lebensmittel", in: app)

        oeffneAusgabenliste(app)
        let zeile = app.descendants(matching: .any)["ausgabenliste.zeile"]
        XCTAssertTrue(zeile.waitForExistence(timeout: 3))
        zeile.tap()

        let betragFeld = app.textFields["erfassung.detail.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        ersetzeInhalt(von: betragFeld, mit: "99,00")
        app.buttons["erfassung.detail.speichern"].tap()

        let rueckgaengig = app.buttons["erfassung.rueckgaengig.schaltflaeche"]
        XCTAssertTrue(rueckgaengig.waitForExistence(timeout: 2))
        rueckgaengig.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "10,00").waitForExistence(timeout: 3),
            "Rückgängig nach einer Bearbeitung muss den vorherigen Betrag wiederherstellen."
        )
        XCTAssertFalse(app.element(dasEnthaelt: "99,00").exists)
    }

    /// Regressionstest zu Opus-Review-Befund B-1: `formatiert()` setzt vor dem Vorbelegen des
    /// Betragsfelds ein geschütztes Leerzeichen (U+00A0) vor das Eurozeichen; ohne die Korrektur in
    /// `Geldbetrag.auswerten` blieb „Speichern" dauerhaft deaktiviert, solange die Person den
    /// vorbelegten Betrag nicht vollständig neu tippte. Dieser Test rührt das Betragsfeld
    /// ausdrücklich **nicht** an.
    @MainActor
    func testBearbeitenOhneBetragsaenderungIstMoeglich() throws {
        let app = starteAppNachEinrichtung()
        erfasseSchnellAusgabe(betrag: "10,00", kategorie: "Lebensmittel", in: app)

        oeffneAusgabenliste(app)
        let zeile = app.descendants(matching: .any)["ausgabenliste.zeile"]
        XCTAssertTrue(zeile.waitForExistence(timeout: 3))
        zeile.tap()

        let betragFeld = app.textFields["erfassung.detail.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))

        let speichern = app.buttons["erfassung.detail.speichern"]
        XCTAssertTrue(speichern.waitForExistence(timeout: 2))
        XCTAssertTrue(
            speichern.isEnabled,
            "Der vorbelegte Betrag muss ohne jede Änderung als gültig gelten (F-09: Bearbeiten anderer Felder)."
        )
        speichern.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "10,00").waitForExistence(timeout: 3),
            "Nach dem Speichern ohne Betragsänderung muss der unveränderte Betrag weiterhin angezeigt werden."
        )
    }

    @MainActor
    func testLeereListeZeigtHinweisOhneAusgaben() throws {
        let app = starteAppNachEinrichtung()
        oeffneAusgabenliste(app)

        XCTAssertTrue(
            app.descendants(matching: .any)["ausgabenliste.leer"].waitForExistence(timeout: 3),
            "Ohne erfasste Ausgaben muss ein Leerzustand statt einer leeren Liste erscheinen."
        )
    }
}
