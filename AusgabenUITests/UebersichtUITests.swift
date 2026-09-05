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

    // MARK: - T-42: „Jüngste Ausgaben“ zeigt Händlername primär (S-8, E-14, P9.1 Schritt 10)

    /// Legt über das Detailformular eine Ausgabe mit einem per Freitext neu angelegten Händler an –
    /// analog `ErfassungDetailUITests.testHaendlerVorschlagWirdBewusstUebernommen`.
    @MainActor
    private func erfasseMitHaendler(betrag: String, kategorie: String, haendler: String, in app: XCUIApplication) {
        let erfassungTab = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTab.waitForExistence(timeout: 2))
        erfassungTab.tap()

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText(betrag)
        app.buttons["erfassung.weitere_details"].tap()
        let kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()
        app.element(mitText: kategorie).tap()
        let haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        haendlerFeld.tap()
        haendlerFeld.typeText(haendler)
        app.buttons["erfassung.detail.speichern"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2))
    }

    /// T-42: Eine Ausgabe mit auflösbarem Händler zeigt in „Jüngste Ausgaben“ den Händlernamen als
    /// primären Text; eine Ausgabe ohne Händler (über die Schnellkategorie erfasst) zeigt stattdessen
    /// den Kategorienamen als primären Fallback (E-14) – keine „Unbekannter Händler“-Anzeige, das gilt
    /// nur für die Auswertungs-Verteilung (E-13), nicht für die Übersicht.
    @MainActor
    func testUebersichtJuengsteAusgabenZeigenHaendlernamePrimaerUndKategorieAlsFallback() throws {
        let app = starteAppNachEinrichtung()

        erfasseMitHaendler(betrag: "12,00", kategorie: "Sonstiges", haendler: "Edeka Nord", in: app)
        erfasseSchnellAusgabe(betrag: "8,00", kategorie: "Lebensmittel", in: app)

        oeffneUebersicht(app)

        // `JuengsteAusgabeZeile` ist als `LabeledContent { Betrag } label: { Titel/Untertitel }`
        // gebaut. Per Accessibility-Hierarchie-Dump ermittelt: Jede Zeile ist ein `Cell` mit einem
        // Icon-`Image`, dem Titel als `StaticText` ohne eigenen Identifier, optional der Kategorie als
        // zweitem `StaticText` ohne Identifier, und dem Betrag als `StaticText` mit dem Identifier
        // `uebersicht.juengste.zeile` (dem `LabeledContent`-Value-Teil) – Titel und Betrag verschmelzen
        // nicht zu einem gemeinsamen `label` (anders als `AusgabenZeile`, ein reiner `HStack` ohne
        // `LabeledContent`). Der Nachweis bindet deshalb Titel und Betrag an dieselbe, über den
        // Betrags-Identifier gefundene Zelle – appweite, von der Zeile losgelöste Texttreffer (auch aus
        // der Kategorieverteilung, die den eigenen Identifier `uebersicht.kategorien.zeile` trägt)
        // können den Test dadurch nicht erfüllen.
        let juengsteZeilen = app.cells.containing(.staticText, identifier: "uebersicht.juengste.zeile")
            .allElementsBoundByIndex

        guard let zeileMitHaendler = juengsteZeilen.first(where: { $0.staticTexts["Edeka Nord"].exists }) else {
            XCTFail("Keine Zeile unter „Jüngste Ausgaben“ mit dem Titel „Edeka Nord“ gefunden.")
            return
        }
        XCTAssertTrue(
            zeileMitHaendler.staticTexts["uebersicht.juengste.zeile"].label.contains("12,00"),
            "Die Zeile mit dem Titel „Edeka Nord“ muss in derselben Zeile den Betrag 12,00 € zeigen, tatsächlich: \(zeileMitHaendler.staticTexts["uebersicht.juengste.zeile"].label)"
        )

        guard let zeileOhneHaendler = juengsteZeilen.first(where: { $0.staticTexts["Lebensmittel"].exists }) else {
            XCTFail("Keine Zeile unter „Jüngste Ausgaben“ mit dem primären Fallback-Titel „Lebensmittel“ gefunden.")
            return
        }
        XCTAssertTrue(
            zeileOhneHaendler.staticTexts["uebersicht.juengste.zeile"].label.contains("8,00"),
            "Die Zeile mit dem Titel „Lebensmittel“ muss in derselben Zeile den Betrag 8,00 € zeigen, tatsächlich: \(zeileOhneHaendler.staticTexts["uebersicht.juengste.zeile"].label)"
        )
        // Beide Zeilen sind bereits durch ihren jeweils exklusiven Titel als unterschiedliche Zeilen
        // belegt: Die Händler-Zeile trägt „Sonstiges“ als Untertitel, nicht „Lebensmittel“ – eine
        // XCUIElement-Gleichheitsprüfung ist dafür nicht nötig (`XCUIElement` ist nicht `Equatable`).
        XCTAssertFalse(
            zeileMitHaendler.staticTexts["Lebensmittel"].exists,
            "Die Händler-Zeile darf nicht zugleich den Fallback-Titel „Lebensmittel“ tragen."
        )
    }
}
