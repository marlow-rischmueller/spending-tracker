//
//  AusgabenListeFilterUITests.swift
//  AusgabenUITests
//

import XCTest

/// UI-Tests für die F-20-Filterleiste der Ausgabenliste (`AusgabenListeFilterleiste`): Zeitraum- und
/// Kategoriefilter, Volltextsuche (inklusive Whitespace-Sonderfall, Entscheidung 14) und die
/// strukturelle Rücksetzung einer nicht mehr passenden Unterkategorie bei Kategoriewechsel
/// (Entscheidung 15, Invariante 13). Alle Tests prüfen echte Bedienabläufe gegen über die Oberfläche
/// tatsächlich persistierte Ausgaben, nicht nur internen Zustand.
final class AusgabenListeFilterUITests: XCTestCase {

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
    /// Monatswechsel-Sonderfälle, identisch zum Muster in `ErfassungDetailUITests`.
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
    private func setzeHaendler(_ text: String, in app: XCUIApplication) {
        let haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        haendlerFeld.tap()
        haendlerFeld.typeText(text)
    }

    @MainActor
    private func setzeNotiz(_ text: String, in app: XCUIApplication) {
        let notizFeld = app.textFields["erfassung.detail.notiz"]
        XCTAssertTrue(notizFeld.waitForExistence(timeout: 2))
        notizFeld.tap()
        notizFeld.typeText(text)
    }

    @MainActor
    private func speichern(in app: XCUIApplication) {
        let speichern = app.buttons["erfassung.detail.speichern"]
        XCTAssertTrue(speichern.waitForExistence(timeout: 2))
        speichern.tap()
    }

    /// Legt über die Stammdatenverwaltung eine Unterkategorie unter der gegebenen Hauptkategorie an
    /// und kehrt zur Verwaltungsliste zurück (identisches Muster wie `ErfassungDetailUITests`).
    @MainActor
    private func legeUnterkategorieAn(
        _ unterkategorieName: String, unter kategorieName: String, in app: XCUIApplication
    ) {
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))

        app.element(mitText: kategorieName).tap()
        XCTAssertTrue(app.descendants(matching: .any)["kategorie.detail"].waitForExistence(timeout: 3))

        app.buttons["verwaltung.unterkategorie.neu.schaltflaeche"].tap()
        let nameFeld = app.textFields["stammdaten.formular.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 2))
        nameFeld.tap()
        nameFeld.typeText(unterkategorieName)
        app.buttons["stammdaten.formular.speichern"].tap()

        XCTAssertTrue(app.element(mitText: unterkategorieName).waitForExistence(timeout: 3))

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))
    }

    // MARK: - Kategorie- und Zeitraumfilter

    /// Drei Ausgaben: A (Lebensmittel, aktueller Monat), B (Wohnen, aktueller Monat), C
    /// (Lebensmittel, auf den Vormonat verschoben). Der Standardfilter (aktueller Monat, alle
    /// Kategorien) zeigt zunächst nur A und B; ein Wechsel auf „Letzte 365 Tage“ macht C zusätzlich
    /// sichtbar (Zeitraumfilter); ein anschließender Kategoriefilter auf „Lebensmittel“ blendet B
    /// wieder aus (Kategoriefilter) und lässt A und C sichtbar.
    @MainActor
    func testAusgabenlisteFilterNachKategorieUndZeitraumSchraenktErgebnisEin() throws {
        let app = starteAppNachEinrichtung()

        erfasseSchnellAusgabe(betrag: "11,11", kategorie: "Lebensmittel", in: app)
        erfasseSchnellAusgabe(betrag: "22,22", kategorie: "Wohnen", in: app)
        erfasseSchnellAusgabe(betrag: "33,33", kategorie: "Lebensmittel", in: app)

        oeffneAusgabenliste(app)
        oeffneBearbeitenFormular(fuerZeileMit: "33,33", in: app)
        waehleTag15DesVormonats(in: app)
        speichern(in: app)

        // Standardfilter (aktueller Monat, alle Kategorien): C liegt jetzt im Vormonat, A und B im
        // aktuellen Monat.
        XCTAssertTrue(app.element(dasEnthaelt: "11,11").waitForExistence(timeout: 3))
        XCTAssertTrue(app.element(dasEnthaelt: "22,22").exists)
        XCTAssertFalse(app.element(dasEnthaelt: "33,33").exists, "Der Vormonat liegt außerhalb des Standardzeitraums.")

        // Zeitraumfilter aktiv ändern: „Letzte 365 Tage“ schließt den Vormonat mit ein.
        let zeitraumPicker = app.descendants(matching: .any)["ausgabenliste.filter.zeitraum"]
        XCTAssertTrue(zeitraumPicker.waitForExistence(timeout: 2))
        zeitraumPicker.tap()
        let letzte365Tage = app.element(mitText: "Letzte 365 Tage")
        XCTAssertTrue(letzte365Tage.waitForExistence(timeout: 2))
        letzte365Tage.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "33,33").waitForExistence(timeout: 3),
            "„Letzte 365 Tage“ muss den auf den Vormonat verschobenen Beleg mit einschließen."
        )
        XCTAssertTrue(app.element(dasEnthaelt: "11,11").exists)
        XCTAssertTrue(app.element(dasEnthaelt: "22,22").exists)

        // Kategoriefilter aktiv ändern: „Lebensmittel“ blendet den Wohnen-Beleg (22,22) aus.
        let kategoriePicker = app.descendants(matching: .any)["ausgabenliste.filter.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 2))
        kategoriePicker.tap()
        let lebensmittel = app.element(mitText: "Lebensmittel")
        XCTAssertTrue(lebensmittel.waitForExistence(timeout: 2))
        lebensmittel.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "11,11").waitForExistence(timeout: 3),
            "Der Lebensmittel-Beleg im aktuellen Monat muss weiterhin sichtbar sein."
        )
        XCTAssertTrue(
            app.element(dasEnthaelt: "33,33").exists,
            "Der Lebensmittel-Beleg im Vormonat muss sichtbar sein."
        )
        XCTAssertFalse(
            app.element(dasEnthaelt: "22,22").exists,
            "Der Wohnen-Beleg muss nach dem Kategoriefilter „Lebensmittel“ verschwinden."
        )
    }

    // MARK: - Volltextsuche

    /// Ausgabe X trägt einen eindeutigen Händlernamen, Ausgabe Y eine eindeutige Notiz. Die
    /// Volltextsuche muss beide unabhängig voneinander finden (F-20: Suche in Händlername und Notiz).
    @MainActor
    func testAusgabenlisteVolltextsucheFindetHaendlerUndNotiz() throws {
        let app = starteAppNachEinrichtung()

        erfasseSchnellAusgabe(betrag: "44,44", kategorie: "Lebensmittel", in: app)
        oeffneAusgabenliste(app)
        oeffneBearbeitenFormular(fuerZeileMit: "44,44", in: app)
        setzeHaendler("Aldi Süd", in: app)
        speichern(in: app)

        let erfassungTab = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTab.waitForExistence(timeout: 2))
        erfassungTab.tap()
        erfasseSchnellAusgabe(betrag: "55,55", kategorie: "Wohnen", in: app)
        oeffneAusgabenliste(app)
        oeffneBearbeitenFormular(fuerZeileMit: "55,55", in: app)
        setzeNotiz("Wocheneinkauf", in: app)
        speichern(in: app)

        let volltextFeld = app.textFields["ausgabenliste.filter.volltext"]
        XCTAssertTrue(volltextFeld.waitForExistence(timeout: 3))

        volltextFeld.tap()
        volltextFeld.typeText("Aldi")
        XCTAssertTrue(
            app.element(dasEnthaelt: "44,44").waitForExistence(timeout: 3),
            "Die Suche nach dem Händlernamen muss den zugehörigen Beleg finden."
        )
        XCTAssertFalse(app.element(dasEnthaelt: "55,55").exists)

        volltextFeld.typeText(String(repeating: "\u{8}", count: "Aldi".count))
        volltextFeld.typeText("Wochen")
        XCTAssertTrue(
            app.element(dasEnthaelt: "55,55").waitForExistence(timeout: 3),
            "Die Suche nach der Notiz muss den zugehörigen Beleg finden."
        )
        XCTAssertFalse(app.element(dasEnthaelt: "44,44").exists)
    }

    /// Ein Suchtext aus ausschließlich Leerzeichen wird identisch zu „kein Textfilter“ behandelt
    /// (Entscheidung 14) – die vollständige, ungefilterte Liste bleibt sichtbar statt eines
    /// (unerklärten) Leerzustands.
    @MainActor
    func testAusgabenlisteVolltextsucheMitNurLeerzeichenZeigtVollstaendigeListe() throws {
        let app = starteAppNachEinrichtung()

        erfasseSchnellAusgabe(betrag: "66,66", kategorie: "Lebensmittel", in: app)
        erfasseSchnellAusgabe(betrag: "77,77", kategorie: "Wohnen", in: app)
        oeffneAusgabenliste(app)

        XCTAssertTrue(app.element(dasEnthaelt: "66,66").waitForExistence(timeout: 3))
        XCTAssertTrue(app.element(dasEnthaelt: "77,77").exists)

        let volltextFeld = app.textFields["ausgabenliste.filter.volltext"]
        XCTAssertTrue(volltextFeld.waitForExistence(timeout: 2))
        volltextFeld.tap()
        volltextFeld.typeText("   ")

        XCTAssertTrue(
            app.element(dasEnthaelt: "66,66").waitForExistence(timeout: 3),
            "Ein Suchtext aus ausschließlich Leerzeichen darf die Liste nicht einschränken."
        )
        XCTAssertTrue(app.element(dasEnthaelt: "77,77").exists)
        XCTAssertFalse(app.descendants(matching: .any)["ausgabenliste.leer_gefiltert"].exists)
    }

    /// Auf leerer Datenbasis (noch keine einzige Ausgabe erfasst) muss ein Suchtext aus
    /// ausschließlich Leerzeichen weiterhin den echten Leerzustand „noch keine Ausgabe erfasst“
    /// zeigen, nicht den Leerzustand „diese Filterkombination hat keine Treffer“ – ein solcher Text
    /// ist laut Entscheidung 14 identisch zu „kein Textfilter“, darf `filterIstAktiv` also nicht
    /// fälschlich aktivieren.
    @MainActor
    func testAusgabenlisteVolltextsucheMitNurLeerzeichenAufLeererDatenbasisZeigtEchtenLeerzustand() throws {
        let app = starteAppNachEinrichtung()
        oeffneAusgabenliste(app)

        XCTAssertTrue(app.descendants(matching: .any)["ausgabenliste.leer"].waitForExistence(timeout: 3))

        let volltextFeld = app.textFields["ausgabenliste.filter.volltext"]
        XCTAssertTrue(volltextFeld.waitForExistence(timeout: 2))
        volltextFeld.tap()
        volltextFeld.typeText("   ")

        XCTAssertTrue(
            app.descendants(matching: .any)["ausgabenliste.leer"].waitForExistence(timeout: 3),
            "Reiner Whitespace muss weiterhin den echten Leerzustand zeigen."
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["ausgabenliste.leer_gefiltert"].exists,
            "Reiner Whitespace darf niemals als aktiver Filter gelten."
        )
    }

    // MARK: - Abhängige Unterkategorie-Auswahl im Filter

    /// Nach Auswahl von Kategorie „Lebensmittel“ und deren neuer Unterkategorie „Supermarkt“ im
    /// Filter verschwindet die Unterkategorie-Auswahl vollständig, sobald auf „Sonstiges“ (ohne
    /// Unterkategorien) gewechselt wird – Entscheidung 15/Invariante 13, beobachtbar über die
    /// tatsächliche Filteroberfläche, nicht über internen Zustand.
    @MainActor
    func testKategoriewechselInDerAusgabenlisteSetztNichtPassendeUnterkategorieZurueck() throws {
        let app = starteAppNachEinrichtung()
        legeUnterkategorieAn("Supermarkt", unter: "Lebensmittel", in: app)
        oeffneAusgabenliste(app)

        let kategoriePicker = app.descendants(matching: .any)["ausgabenliste.filter.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()
        app.element(mitText: "Lebensmittel").tap()

        let unterkategoriePicker = app.descendants(matching: .any)["ausgabenliste.filter.unterkategorie"]
        XCTAssertTrue(
            unterkategoriePicker.waitForExistence(timeout: 3),
            "„Lebensmittel“ hat jetzt eine Unterkategorie und muss die Unterkategorie-Auswahl anbieten."
        )
        unterkategoriePicker.tap()
        app.element(mitText: "Supermarkt").tap()

        kategoriePicker.tap()
        app.element(mitText: "Sonstiges").tap()

        XCTAssertTrue(
            unterkategoriePicker.waitForNonExistence(timeout: 3),
            "Nach dem Wechsel zu „Sonstiges“ (ohne Unterkategorien) darf keine Unterkategorie-Auswahl mehr sichtbar sein."
        )
    }
}
