//
//  StandardZahlungsquelleUITests.swift
//  AusgabenUITests
//

import XCTest

/// Gezielte UI-Tests zur Standard-Zahlungsquelle (P9.1, E-10): Kennzeichnung und Wahl in der
/// Verwaltung, die erzwungene Nachfolgeentscheidung beim Archivieren sowie die Vorbelegung in der
/// Erfassung. Bewusst auf diese drei Punkte begrenzt – alles Übrige deckt die Domänen- und
/// Persistenzebene ab.
final class StandardZahlungsquelleUITests: XCTestCase {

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

    @MainActor
    private func legeZahlungsquellenAn(_ namen: [String], in app: XCUIApplication) {
        oeffneVerwaltung(app)
        for name in namen {
            app.buttons["verwaltung.zahlungsquelle.neu.schaltflaeche"].tap()
            let nameFeld = app.textFields["stammdaten.formular.name"]
            XCTAssertTrue(nameFeld.waitForExistence(timeout: 2))
            nameFeld.tap()
            nameFeld.typeText(name)
            app.buttons["stammdaten.formular.speichern"].tap()
            // „Lists sind lazy“ (docs/testing/README.md, analog `SicherungImportUITests`): Seit P9.1
            // Schritt 5 existiert „Bar" bereits als zusätzliche Zeile vor jeder hier angelegten Quelle
            // – bei mehreren neuen Quellen schiebt das spätere Einträge unter den sichtbaren Bereich,
            // ohne Scroll-Ausweich schlägt der Existenznachweis dann fehl.
            XCTAssertTrue(scrolleBisSichtbar(app.element(mitText: name), in: app))
        }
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

    @MainActor
    private func oeffneZahlungsquelle(_ name: String, in app: XCUIApplication) {
        app.element(mitText: name).tap()
        XCTAssertTrue(app.descendants(matching: .any)["zahlungsquelle.detail"].waitForExistence(timeout: 3))
    }

    /// Schließt das Erfassungs-Detailformular über „Abbrechen“. Die Schaltfläche trägt keine eigene
    /// Accessibility-Kennung (`ErfassungDetailAnsicht`); adressiert wird sie deshalb über ihre
    /// sichtbare, deutsche Beschriftung in der Navigationsleiste.
    @MainActor
    private func schliesseFormular(_ app: XCUIApplication) {
        let abbrechen = app.navigationBars.buttons["Abbrechen"]
        XCTAssertTrue(abbrechen.waitForExistence(timeout: 2))
        abbrechen.tap()
    }

    @MainActor
    private func zurueckZurVerwaltungsliste(_ app: XCUIApplication) {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))
    }

    /// Archiviert die einzige aktive Zahlungsquelle „Bar“ (automatische Ersteinrichtung, P9.1
    /// Schritt 5) über den „keine verbleibt“-Fall der Nachfolgeentscheidung (E-10,
    /// `ZahlungsquelleDetailAnsicht.archivierenMitUebergabe(an:)` mit `neuerStandard: nil`) – danach
    /// existiert weder eine aktive noch eine markierte Zahlungsquelle. Der einzige über die reguläre
    /// Verwaltungs-UI erreichbare Weg dahin: Die beiden anderen Nachfolgefälle
    /// (`StandardquelleUebergabeAnsicht`) markieren stattdessen ausdrücklich eine Nachfolgerin und
    /// hinterlassen deshalb gerade **keine** unmarkierte Ausgangslage. Tests, die „genau eine aktive
    /// Quelle ohne Markierung“ bzw. „mehrere aktive Quellen ohne Markierung“ prüfen wollen, rufen dies
    /// vor `legeZahlungsquellenAn(...)` auf – sonst wäre „Bar“ bereits eine zusätzliche, markierte
    /// aktive Quelle. `oeffneZahlungsquelle(_:in:)` passt hier nicht: Die Zeile trägt zu diesem
    /// Zeitpunkt bereits das kombinierte Label „Bar“ + „Standard“ (`StammdatenZeile`), ein exakter
    /// Textvergleich träfe sie nicht.
    @MainActor
    private func archiviereBar(in app: XCUIApplication) {
        oeffneVerwaltung(app)
        let barZeile = app.element(dasEnthaelt: "Bar")
        XCTAssertTrue(barZeile.waitForExistence(timeout: 3))
        barZeile.tap()
        XCTAssertTrue(app.descendants(matching: .any)["zahlungsquelle.detail"].waitForExistence(timeout: 3))
        app.buttons["zahlungsquelle.archivieren.schaltflaeche"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["zahlungsquelle.uebergabe"].waitForExistence(timeout: 3))
        let bestaetigen = app.buttons["zahlungsquelle.uebergabe.bestaetigen.schaltflaeche"]
        XCTAssertTrue(bestaetigen.waitForExistence(timeout: 2))
        XCTAssertTrue(
            bestaetigen.isEnabled,
            "Ohne verbleibende aktive Quelle gibt es nichts zu wählen – die Bestätigung ist direkt aktiv."
        )
        bestaetigen.tap()
        XCTAssertTrue(app.descendants(matching: .any)["zahlungsquelle.detail"].waitForExistence(timeout: 3))
        zurueckZurVerwaltungsliste(app)
    }

    // MARK: - Kennzeichnung und Wahl

    /// E-10 Ableitungsregel 2: Genau eine aktive Quelle ist auch ohne persistierte Markierung die
    /// wirksame Standardquelle – und muss als solche gekennzeichnet sein. Die automatische
    /// Ersteinrichtung (P9.1 Schritt 5) legt „Bar“ bereits markiert an; `archiviereBar(in:)` stellt
    /// die für diesen Nachweis nötige unmarkierte Ausgangslage her, bevor „Bargeld“ als einzige aktive
    /// Quelle entsteht.
    @MainActor
    func testEinzigeZahlungsquelleIstAlsStandardGekennzeichnet() throws {
        let app = starteAppNachEinrichtung()
        archiviereBar(in: app)
        legeZahlungsquellenAn(["Bargeld"], in: app)

        XCTAssertTrue(
            app.element(dasEnthaelt: "Standard").waitForExistence(timeout: 3),
            "Die einzige aktive Zahlungsquelle muss in der Verwaltungsliste als Standard gekennzeichnet sein."
        )

        oeffneZahlungsquelle("Bargeld", in: app)
        XCTAssertTrue(app.element(dasEnthaelt: "Für neue Ausgaben").waitForExistence(timeout: 2))
        XCTAssertFalse(
            app.buttons["zahlungsquelle.standard.festlegen.schaltflaeche"].exists,
            "Für die bereits wirksame Standardquelle gibt es nichts festzulegen."
        )
    }

    /// E-10 Regel 3/4: Bei mehreren aktiven Quellen gibt es ohne ausdrückliche Wahl keine
    /// Standardquelle; die Wahl in der Verwaltung setzt sie und ist unmittelbar sichtbar. Wie oben:
    /// `archiviereBar(in:)` entfernt zuerst die automatisch angelegte, markierte „Bar“, sonst wäre sie
    /// eine dritte, bereits markierte aktive Quelle.
    @MainActor
    func testStandardquelleKannAusgewaehltUndGewechseltWerden() throws {
        let app = starteAppNachEinrichtung()
        archiviereBar(in: app)
        legeZahlungsquellenAn(["Bargeld", "Kreditkarte"], in: app)

        XCTAssertFalse(
            app.element(dasEnthaelt: "Standard").exists,
            "Bei zwei aktiven Quellen ohne Markierung darf keine als Standard gekennzeichnet sein."
        )

        oeffneZahlungsquelle("Kreditkarte", in: app)
        let festlegen = app.buttons["zahlungsquelle.standard.festlegen.schaltflaeche"]
        XCTAssertTrue(festlegen.waitForExistence(timeout: 2))
        festlegen.tap()
        XCTAssertTrue(app.element(dasEnthaelt: "Für neue Ausgaben").waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["zahlungsquelle.standard.festlegen.schaltflaeche"].exists)

        zurueckZurVerwaltungsliste(app)
        XCTAssertTrue(app.element(dasEnthaelt: "Standard").waitForExistence(timeout: 3))

        // Wechsel auf die andere Quelle: Die vorherige verliert die Kennzeichnung.
        oeffneZahlungsquelle("Bargeld", in: app)
        let festlegenBargeld = app.buttons["zahlungsquelle.standard.festlegen.schaltflaeche"]
        XCTAssertTrue(festlegenBargeld.waitForExistence(timeout: 2))
        festlegenBargeld.tap()
        XCTAssertTrue(app.element(dasEnthaelt: "Für neue Ausgaben").waitForExistence(timeout: 3))

        zurueckZurVerwaltungsliste(app)
        oeffneZahlungsquelle("Kreditkarte", in: app)
        XCTAssertTrue(
            app.buttons["zahlungsquelle.standard.festlegen.schaltflaeche"].waitForExistence(timeout: 2),
            "Nach dem Wechsel darf höchstens eine Quelle die Standardkennzeichnung tragen."
        )
    }

    // MARK: - Archivierung der Standardquelle

    /// E-10: Beim Archivieren der Standardquelle wird die Nachfolge ausdrücklich und ohne Vorauswahl
    /// entschieden; ein Abbruch verändert nichts.
    @MainActor
    func testArchivierenDerStandardquelleVerlangtEineNachfolgeentscheidung() throws {
        let app = starteAppNachEinrichtung()
        legeZahlungsquellenAn(["Bargeld", "Kreditkarte", "Girokonto"], in: app)

        oeffneZahlungsquelle("Bargeld", in: app)
        app.buttons["zahlungsquelle.standard.festlegen.schaltflaeche"].tap()
        XCTAssertTrue(app.element(dasEnthaelt: "Für neue Ausgaben").waitForExistence(timeout: 3))

        // Archivieren öffnet die Übergabe-Auswahl, nicht direkt die Archivierung.
        app.buttons["zahlungsquelle.archivieren.schaltflaeche"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["zahlungsquelle.uebergabe"].waitForExistence(timeout: 3))

        let bestaetigen = app.buttons["zahlungsquelle.uebergabe.bestaetigen.schaltflaeche"]
        XCTAssertTrue(bestaetigen.waitForExistence(timeout: 2))
        XCTAssertFalse(
            bestaetigen.isEnabled,
            "Ohne getroffene Wahl darf die Archivierung nicht abschließbar sein – es gibt keine Vorauswahl."
        )

        // Abbrechen verändert nichts.
        app.buttons["zahlungsquelle.uebergabe.abbrechen.schaltflaeche"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["zahlungsquelle.detail"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.element(dasEnthaelt: "Für neue Ausgaben").waitForExistence(timeout: 2))
        XCTAssertFalse(app.element(dasEnthaelt: "Archiviert").exists)

        // Zweiter Anlauf mit Wahl: Die gewählte Quelle übernimmt den Standard.
        app.buttons["zahlungsquelle.archivieren.schaltflaeche"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["zahlungsquelle.uebergabe"].waitForExistence(timeout: 3))
        app.element(mitText: "Girokonto").tap()
        let bestaetigenNachWahl = app.buttons["zahlungsquelle.uebergabe.bestaetigen.schaltflaeche"]
        XCTAssertTrue(bestaetigenNachWahl.isEnabled)
        bestaetigenNachWahl.tap()

        XCTAssertTrue(app.descendants(matching: .any)["zahlungsquelle.detail"].waitForExistence(timeout: 3))
        zurueckZurVerwaltungsliste(app)

        oeffneZahlungsquelle("Girokonto", in: app)
        XCTAssertTrue(
            app.element(dasEnthaelt: "Für neue Ausgaben").waitForExistence(timeout: 2),
            "Die gewählte Nachfolgequelle muss danach die Standardquelle sein."
        )
        zurueckZurVerwaltungsliste(app)

        oeffneZahlungsquelle("Bargeld", in: app)
        XCTAssertTrue(
            app.buttons["zahlungsquelle.archivieren.schaltflaeche"].waitForExistence(timeout: 2))
        XCTAssertFalse(
            app.buttons["zahlungsquelle.standard.festlegen.schaltflaeche"].exists,
            "Eine archivierte Quelle kann nie Standardquelle sein und bietet die Wahl deshalb nicht an."
        )
    }

    // MARK: - Vorbelegung in der Erfassung

    /// E-10: Eine neue Erfassung verwendet die wirksame Standardquelle – sowohl über die
    /// Schnellerfassung als auch im Detailformular. Das Bearbeiten einer bestehenden Ausgabe bewahrt
    /// dagegen deren gespeicherte Zahlungsquelle.
    @MainActor
    func testNeueErfassungWirdMitDerStandardquelleVorbelegt() throws {
        let app = starteAppNachEinrichtung()
        legeZahlungsquellenAn(["Bargeld", "Kreditkarte"], in: app)
        oeffneZahlungsquelle("Kreditkarte", in: app)
        app.buttons["zahlungsquelle.standard.festlegen.schaltflaeche"].tap()
        XCTAssertTrue(app.element(dasEnthaelt: "Für neue Ausgaben").waitForExistence(timeout: 3))
        // Zurück auf die Liste, bevor der Reiter gewechselt wird: Der Verwaltungs-`NavigationStack`
        // behält seinen Zustand, eine spätere Rückkehr zeigt sonst weiterhin die Detailansicht.
        zurueckZurVerwaltungsliste(app)

        // Detailformular einer Neuanlage: Zahlungsquelle ist vorbelegt.
        let erfassungTab = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTab.waitForExistence(timeout: 3))
        erfassungTab.tap()
        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("1250")
        app.buttons["erfassung.weitere_details"].tap()

        let zahlungsquellePicker = app.descendants(matching: .any)["erfassung.detail.zahlungsquelle"]
        XCTAssertTrue(zahlungsquellePicker.waitForExistence(timeout: 3))
        XCTAssertTrue(
            zahlungsquellePicker.label.contains("Kreditkarte") || zahlungsquellePicker.value as? String == "Kreditkarte",
            "Eine neue Ausgabe muss mit der wirksamen Standardquelle vorbelegt sein, gefunden: "
                + "\(zahlungsquellePicker.label) / \(String(describing: zahlungsquellePicker.value))"
        )
        schliesseFormular(app)

        // Schnellerfassung: speichert ebenfalls mit der Standardquelle. Nachweis über das erneute
        // Öffnen des Eintrags – die Liste selbst zeigt keine Zahlungsquelle an.
        let kategorie = app.element(mitText: "Lebensmittel")
        XCTAssertTrue(kategorie.waitForExistence(timeout: 3))
        kategorie.tap()
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 3))

        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        ausgabenTab.tap()
        let zeile = app.descendants(matching: .any)["ausgabenliste.zeile"]
        XCTAssertTrue(zeile.waitForExistence(timeout: 3))
        zeile.tap()
        let bearbeitenPicker = app.descendants(matching: .any)["erfassung.detail.zahlungsquelle"]
        XCTAssertTrue(bearbeitenPicker.waitForExistence(timeout: 3))
        XCTAssertTrue(
            bearbeitenPicker.label.contains("Kreditkarte") || bearbeitenPicker.value as? String == "Kreditkarte",
            "Die per Schnellerfassung gespeicherte Ausgabe muss die Standardquelle tragen."
        )
        schliesseFormular(app)

        // Standard wechseln – die bereits gespeicherte Ausgabe behält ihre Zahlungsquelle (I-1a).
        oeffneVerwaltung(app)
        oeffneZahlungsquelle("Bargeld", in: app)
        app.buttons["zahlungsquelle.standard.festlegen.schaltflaeche"].tap()
        XCTAssertTrue(app.element(dasEnthaelt: "Für neue Ausgaben").waitForExistence(timeout: 3))
        zurueckZurVerwaltungsliste(app)

        ausgabenTab.tap()
        let zeileErneut = app.descendants(matching: .any)["ausgabenliste.zeile"]
        XCTAssertTrue(zeileErneut.waitForExistence(timeout: 3))
        zeileErneut.tap()
        let unveraenderterPicker = app.descendants(matching: .any)["erfassung.detail.zahlungsquelle"]
        XCTAssertTrue(unveraenderterPicker.waitForExistence(timeout: 3))
        XCTAssertTrue(
            unveraenderterPicker.label.contains("Kreditkarte")
                || unveraenderterPicker.value as? String == "Kreditkarte",
            "Ein Standardwechsel darf die Zahlungsquelle einer bestehenden Ausgabe nicht ersetzen."
        )
    }
}
