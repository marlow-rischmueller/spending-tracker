//
//  UebersichtUITests.swift
//  AusgabenUITests
//

import XCTest

/// UI-Tests für die Monatsübersicht (F-17): Kennzahlen (Gesamtsumme, Anzahl, jüngste Ausgaben) sowie
/// der K11-Vergleich zur Vorperiode – sowohl der berechnete Prozentwert als auch der Sonderfall ohne
/// Vergleichsdaten (Invariante 11). Alle Tests prüfen echte Bedienabläufe gegen über die Oberfläche
/// tatsächlich persistierte Ausgaben, nicht nur internen Zustand.
final class UebersichtUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Hilfsfunktionen (bewusst je Testdatei dupliziert, analog bestehender Testdateien)

    @MainActor
    private func erfasseSchnellAusgabe(betrag: String, kategorie: String, in app: XCUIApplication) {
        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText(betrag)
        let kategorieElement = app.element(mitText: kategorie)
        XCTAssertTrue(kategorieElement.waitForExistence(timeout: 2))
        kategorieElement.tap()
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2))
    }

    @MainActor
    private func oeffneUebersicht(_ app: XCUIApplication) {
        let uebersichtTab = app.tabBars.buttons["Übersicht"]
        XCTAssertTrue(uebersichtTab.waitForExistence(timeout: 2))
        uebersichtTab.tap()
    }

    @MainActor
    private func oeffneAusgabenliste(_ app: XCUIApplication) {
        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()
    }

    /// Öffnet über die Ausgabenliste das Bearbeiten-Formular der Zeile, deren Beschriftung `betrag`
    /// enthält (eindeutig, solange sich `betrag` von allen übrigen sichtbaren Zeilen unterscheidet).
    @MainActor
    private func oeffneBearbeitenFormular(fuerZeileMit betrag: String, in app: XCUIApplication) {
        let zeile = app.element(dasEnthaelt: betrag)
        XCTAssertTrue(zeile.waitForExistence(timeout: 3))
        zeile.tap()
        XCTAssertTrue(app.textFields["erfassung.detail.betrag"].waitForExistence(timeout: 3))
    }

    /// Verschiebt das Datum der aktuell geöffneten Ausgabe auf „Tag 15 des Vormonats“ – unabhängig
    /// vom tatsächlichen Ausführungstag immer innerhalb des gültigen Bereichs (`...heute`) und ohne
    /// Monatswechsel-Sonderfälle, identisch zum Muster in `AusgabenListeFilterUITests`.
    @MainActor
    private func waehleTag15DesVormonats(in app: XCUIApplication) {
        let datumsauswahl = app.buttons["Datumsauswahl"]
        XCTAssertTrue(datumsauswahl.waitForExistence(timeout: 2))
        datumsauswahl.tap()

        let vorherigerMonat = app.buttons["DatePicker.PreviousMonth"]
        XCTAssertTrue(vorherigerMonat.waitForExistence(timeout: 2))
        vorherigerMonat.tap()

        let tag15 = app.staticTexts["15"]
        XCTAssertTrue(tag15.waitForExistence(timeout: 2))
        tag15.tap()

        let schliessen = app.buttons["PopoverDismissRegion"]
        XCTAssertTrue(schliessen.waitForExistence(timeout: 2))
        schliessen.tap()
    }

    @MainActor
    private func speichern(in app: XCUIApplication) {
        let speichern = app.buttons["erfassung.detail.speichern"]
        XCTAssertTrue(speichern.waitForExistence(timeout: 2))
        speichern.tap()
    }

    // MARK: - Kennzahlen und jüngste Ausgaben

    /// Zwei über die Schnellerfassung persistierte Ausgaben im aktuellen Monat: Gesamtsumme und
    /// Anzahl der Übersicht müssen die tatsächliche Summe/Anzahl zeigen, beide Beträge müssen unter
    /// „Jüngste Ausgaben“ sichtbar sein.
    @MainActor
    func testUebersichtZeigtGesamtsummeAnzahlUndJuengsteAusgaben() throws {
        let app = starteAppNachEinrichtung()

        erfasseSchnellAusgabe(betrag: "12,34", kategorie: "Lebensmittel", in: app)
        erfasseSchnellAusgabe(betrag: "56,78", kategorie: "Wohnen", in: app)

        oeffneUebersicht(app)

        let gesamtausgaben = app.descendants(matching: .any)["uebersicht.gesamtausgaben"]
        XCTAssertTrue(gesamtausgaben.waitForExistence(timeout: 3))
        XCTAssertTrue(
            gesamtausgaben.label.contains("69,12"),
            "Gesamtsumme muss 12,34 € + 56,78 € = 69,12 € entsprechen, tatsächlich: \(gesamtausgaben.label)"
        )

        let anzahl = app.descendants(matching: .any)["uebersicht.anzahl"]
        XCTAssertTrue(anzahl.waitForExistence(timeout: 2))
        XCTAssertTrue(
            anzahl.label.contains("2"),
            "Bei zwei erfassten Ausgaben muss die Anzahl 2 sein, tatsächlich: \(anzahl.label)"
        )

        XCTAssertTrue(app.element(dasEnthaelt: "12,34").waitForExistence(timeout: 3))
        XCTAssertTrue(app.element(dasEnthaelt: "56,78").exists)
    }

    // MARK: - Vergleich zur Vorperiode (K11)

    /// Auf einer frisch eingerichteten App gibt es keine Ausgaben im Vormonat – der Vergleichswert
    /// muss „keine Vergleichsdaten“ zeigen statt einer Division durch null oder einer falschen
    /// Prozentzahl (Invariante 11), auch wenn der aktuelle Monat selbst Ausgaben enthält.
    @MainActor
    func testUebersichtOhneVorperiodeAusgabenZeigtKeineVergleichsdaten() throws {
        let app = starteAppNachEinrichtung()

        erfasseSchnellAusgabe(betrag: "10,00", kategorie: "Lebensmittel", in: app)
        oeffneUebersicht(app)

        let vergleich = app.descendants(matching: .any)["uebersicht.vergleich"]
        XCTAssertTrue(vergleich.waitForExistence(timeout: 3))
        XCTAssertTrue(
            vergleich.label.contains("Keine Vergleichsdaten"),
            "Ohne Ausgaben im Vormonat darf kein Prozentwert erscheinen, tatsächlich: \(vergleich.label)"
        )
    }

    /// Eine Ausgabe im aktuellen Monat (100,00 €) und eine auf den Vormonat verschobene Ausgabe
    /// (50,00 €) ergeben einen tatsächlich berechneten Vergleichswert von +100 % – belegt, dass der
    /// K11-Vergleich mit echten Daten verdrahtet ist, nicht nur der Sonderfall „keine Vergleichsdaten“.
    @MainActor
    func testUebersichtVergleichZeigtProzentualeVeraenderungGegenueberVormonat() throws {
        let app = starteAppNachEinrichtung()

        erfasseSchnellAusgabe(betrag: "100,00", kategorie: "Lebensmittel", in: app)
        erfasseSchnellAusgabe(betrag: "50,00", kategorie: "Wohnen", in: app)

        oeffneAusgabenliste(app)
        oeffneBearbeitenFormular(fuerZeileMit: "50,00", in: app)
        waehleTag15DesVormonats(in: app)
        speichern(in: app)

        oeffneUebersicht(app)

        let vergleich = app.descendants(matching: .any)["uebersicht.vergleich"]
        XCTAssertTrue(vergleich.waitForExistence(timeout: 3))
        XCTAssertTrue(
            vergleich.label.contains("100,0"),
            "100,00 € gegenüber 50,00 € Vorperiode entspricht +100,0 %, tatsächlich: \(vergleich.label)"
        )
        XCTAssertTrue(vergleich.label.contains("%"))
        XCTAssertTrue(vergleich.label.contains("+"), "Eine Steigerung muss mit einem Vorzeichen angezeigt werden.")
    }
}
