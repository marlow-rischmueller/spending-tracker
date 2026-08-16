//
//  ErfassungDetailUITests.swift
//  AusgabenUITests
//

import XCTest

/// UI-Tests für das vollständige Detailformular (`ErfassungDetailAnsicht`): Bearbeiten mehrerer
/// Felder gleichzeitig, bewusstes Übernehmen eines Händler-Vorschlags sowie die strukturelle
/// Verhinderung ungültiger Betrags-/Datumszustände (F-02, F-03, F-05, F-09).
final class ErfassungDetailUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Vorbereitung: Zahlungsquelle (Einrichtung) und Unterkategorie (Verwaltung)

    /// Durchläuft die Einrichtung und trägt dabei eine Zahlungsquelle ein, damit sie für das
    /// Detailformular auswählbar ist – ohne Einrichtung existiert keine einzige Zahlungsquelle.
    @MainActor
    private func starteAppMitZahlungsquelle(name: String) -> XCUIApplication {
        let app = starteAppFrisch()
        let textfeld = app.textFields["einrichtung.zahlungsquelle.textfeld"]
        XCTAssertTrue(textfeld.waitForExistence(timeout: 3))
        textfeld.tap()
        textfeld.typeText(name)
        app.buttons["einrichtung.zahlungsquelle.hinzufuegen"].tap()
        let fertig = app.buttons["einrichtung.fertig"]
        XCTAssertTrue(fertig.waitForExistence(timeout: 2))
        fertig.tap()
        return app
    }

    /// Legt über die Stammdatenverwaltung eine Unterkategorie unter der gegebenen Hauptkategorie an
    /// und kehrt zur Verwaltungsliste zurück.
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

        XCTAssertTrue(
            app.element(mitText: unterkategorieName).waitForExistence(timeout: 3),
            "Die neue Unterkategorie muss unmittelbar in der Kategorie-Detailansicht erscheinen."
        )

        // Zurück zur Verwaltungsliste, damit nachfolgende Navigation (z. B. zur Erfassung) von einem
        // definierten Ausgangspunkt aus startet.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))
    }

    @MainActor
    private func erfasseSchnellAusgabe(betrag: String, kategorie: String, in app: XCUIApplication) {
        let erfassungTab = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTab.waitForExistence(timeout: 3))
        erfassungTab.tap()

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
    private func oeffneAusgabenlisteUndErsteZeile(_ app: XCUIApplication) {
        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()
        let zeile = app.descendants(matching: .any)["ausgabenliste.zeile"]
        XCTAssertTrue(zeile.waitForExistence(timeout: 3))
        zeile.tap()
        XCTAssertTrue(app.textFields["erfassung.detail.betrag"].waitForExistence(timeout: 3))
    }

    /// Datum: „einen Monat zurück, Tag 15" – unabhängig vom tatsächlichen Ausführungstag immer
    /// innerhalb des gültigen Bereichs (`...heute`, F-02) und ohne Monatswechsel-Sonderfälle (jeder
    /// Monat hat mindestens 28 Tage), anders als z. B. „gestern", das am Monatsanfang in den
    /// Vormonat fiele und eine Fallunterscheidung bräuchte.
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

        // Die Tagesauswahl setzt den Wert sofort, schließt das Einblendmenü aber nicht automatisch.
        let schliessen = app.buttons["PopoverDismissRegion"]
        XCTAssertTrue(schliessen.waitForExistence(timeout: 2))
        schliessen.tap()
    }

    private func erwarteterVormonatstag15AlsText() -> String {
        let heute = Date()
        let vormonat = Calendar.current.date(byAdding: .month, value: -1, to: heute) ?? heute
        let komponenten = Calendar.current.dateComponents([.year, .month], from: vormonat)
        let jahr = komponenten.year ?? 2026
        let monat = komponenten.month ?? 1
        return String(format: "15.%02d.%d", monat, jahr)
    }

    // MARK: - Vollständiger Bearbeiten-Ablauf

    /// Ändert in einem einzigen Bearbeiten-Vorgang Datum, Unterkategorie, Zahlungsquelle und Notiz
    /// und prüft danach über einen belastbaren beobachtbaren Zustand, dass alle vier Änderungen
    /// tatsächlich persistiert wurden: Das erneute Öffnen desselben Eintrags muss alle vier Werte
    /// wieder vorbelegt zeigen – nicht nur ein einzelnes Anzeigefeld der Liste, das ohnehin nur
    /// Kategorie, Händler, Betrag und Datum zeigt (`AusgabenZeile`), aber weder Unterkategorie noch
    /// Zahlungsquelle noch Notiz.
    @MainActor
    func testBearbeitenAktualisiertDatumUnterkategorieZahlungsquelleUndNotiz() throws {
        let app = starteAppMitZahlungsquelle(name: "Girokonto")
        legeUnterkategorieAn("Supermarkt", unter: "Lebensmittel", in: app)
        erfasseSchnellAusgabe(betrag: "25,00", kategorie: "Lebensmittel", in: app)

        oeffneAusgabenlisteUndErsteZeile(app)

        waehleTag15DesVormonats(in: app)

        let unterkategoriePicker = app.descendants(matching: .any)["erfassung.detail.unterkategorie"]
        XCTAssertTrue(unterkategoriePicker.waitForExistence(timeout: 3), "Lebensmittel hat jetzt eine Unterkategorie.")
        unterkategoriePicker.tap()
        let supermarkt = app.element(mitText: "Supermarkt")
        XCTAssertTrue(supermarkt.waitForExistence(timeout: 2))
        supermarkt.tap()

        let zahlungsquellePicker = app.descendants(matching: .any)["erfassung.detail.zahlungsquelle"]
        XCTAssertTrue(zahlungsquellePicker.waitForExistence(timeout: 2))
        zahlungsquellePicker.tap()
        let girokonto = app.element(mitText: "Girokonto")
        XCTAssertTrue(girokonto.waitForExistence(timeout: 2))
        girokonto.tap()

        let notizFeld = app.textFields["erfassung.detail.notiz"]
        XCTAssertTrue(notizFeld.waitForExistence(timeout: 2))
        notizFeld.tap()
        notizFeld.typeText("Wocheneinkauf")

        let speichern = app.buttons["erfassung.detail.speichern"]
        XCTAssertTrue(speichern.isEnabled)
        speichern.tap()

        // Beobachtbarer Zustand: Der Eintrag erneut öffnen und prüfen, dass alle vier Änderungen aus
        // der Persistenz zurückgelesen wurden – nicht nur, dass „Speichern" ohne Fehler durchlief.
        oeffneAusgabenlisteUndErsteZeile(app)

        let datumsauswahlNachher = app.buttons["Datumsauswahl"]
        XCTAssertTrue(datumsauswahlNachher.waitForExistence(timeout: 2))
        XCTAssertEqual(
            datumsauswahlNachher.value as? String,
            erwarteterVormonatstag15AlsText(),
            "Das geänderte Datum muss nach dem erneuten Öffnen wieder vorbelegt sein."
        )

        XCTAssertTrue(
            app.buttons["erfassung.detail.unterkategorie"].waitForExistence(timeout: 2)
        )
        XCTAssertTrue(
            app.element(dasEnthaelt: "Supermarkt").exists,
            "Die geänderte Unterkategorie muss nach dem erneuten Öffnen wieder vorbelegt sein."
        )
        XCTAssertTrue(
            app.element(dasEnthaelt: "Girokonto").exists,
            "Die geänderte Zahlungsquelle muss nach dem erneuten Öffnen wieder vorbelegt sein."
        )
        let notizFeldNachher = app.textFields["erfassung.detail.notiz"]
        XCTAssertEqual(
            notizFeldNachher.value as? String,
            "Wocheneinkauf",
            "Die geänderte Notiz muss nach dem erneuten Öffnen wieder vorbelegt sein."
        )
    }

    // MARK: - Händler-Vorschlag bewusst übernehmen

    @MainActor
    func testHaendlerVorschlagWirdBewusstUebernommen() throws {
        let app = starteAppNachEinrichtung()

        // Ein unabhängiger, per Schnellkategorie gespeicherter Beleg zuerst – nicht Teil dieser Prüfung
        // selbst, sondern nur, um den Erfassung-Tab in einen definierten Ausgangszustand (leere Felder
        // nach dem Speichern) zu versetzen, bevor der eigentliche erste Beleg mit „Aldi Süd" folgt.
        erfasseSchnellAusgabe(betrag: "10,00", kategorie: "Lebensmittel", in: app)
        let erfassungTab = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTab.waitForExistence(timeout: 2))
        erfassungTab.tap()

        // Erster Beleg: legt "Aldi Süd" als neuen Händler per Freitext an.
        let betragFeld1 = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld1.waitForExistence(timeout: 3))
        betragFeld1.tap()
        betragFeld1.typeText("12,00")
        app.buttons["erfassung.weitere_details"].tap()
        var kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()
        app.element(mitText: "Sonstiges").tap()
        var haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        haendlerFeld.tap()
        haendlerFeld.typeText("Aldi Süd")
        app.buttons["erfassung.detail.speichern"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2))

        // Zweiter Beleg: Vorschlag "Aldi Süd" bewusst übernehmen, ohne den Text danach zu ändern.
        let betragFeld2 = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld2.waitForExistence(timeout: 3))
        betragFeld2.tap()
        betragFeld2.typeText("7,50")
        app.buttons["erfassung.weitere_details"].tap()
        kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()
        app.element(mitText: "Sonstiges").tap()

        haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        haendlerFeld.tap()
        haendlerFeld.typeText("Aldi")

        let vorschlag = app.buttons["Aldi Süd"]
        XCTAssertTrue(
            vorschlag.waitForExistence(timeout: 3), "Der bestehende Händler „Aldi Süd“ muss vorgeschlagen werden.")
        vorschlag.tap()

        // Die Übernahme selbst muss sichtbar sein, bevor überhaupt gespeichert wird: Das Textfeld
        // übernimmt den vorgeschlagenen Namen, und der Vorschlag verschwindet (`haendlerVorschlaege`
        // wird geleert) – andernfalls bewiese ein anschließend grüner Test nicht, dass tatsächlich
        // etwas übernommen wurde.
        XCTAssertEqual(
            haendlerFeld.value as? String, "Aldi Süd",
            "Das Händlerfeld muss nach der Übernahme den vorgeschlagenen Namen zeigen.")
        XCTAssertFalse(
            app.buttons["erfassung.detail.haendler.vorschlag"].exists,
            "Nach der Übernahme darf kein Vorschlag mehr angeboten werden.")

        let speichern = app.buttons["erfassung.detail.speichern"]
        XCTAssertTrue(speichern.waitForExistence(timeout: 2))
        XCTAssertTrue(speichern.isEnabled, "Nach Übernahme eines Vorschlags muss Speichern sofort nutzbar sein.")
        speichern.tap()

        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()

        XCTAssertTrue(app.element(dasEnthaelt: "12,00").waitForExistence(timeout: 3))
        XCTAssertTrue(app.element(dasEnthaelt: "7,50").exists)

        // Belastbarer Nachweis, dass der zweite Beleg tatsächlich mit dem übernommenen Händler
        // verknüpft wurde (nicht nur, dass „Speichern" ohne Fehler durchlief): Die Zeile mit „7,50"
        // muss denselben, bewusst übernommenen Händlernamen „Aldi Süd" zeigen. `AusgabenZeile`
        // kombiniert Kategorie, Händler, Betrag und Datum zu einer zugänglichen Beschriftung, daher
        // reicht ein einziges Element mit beiden Teiltexten als Nachweis.
        let zeileMitUebernommenemHaendler = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS[c] %@ AND label CONTAINS[c] %@", "7,50", "Aldi Süd")
        ).firstMatch
        XCTAssertTrue(
            zeileMitUebernommenemHaendler.exists,
            "Der zweite Beleg (7,50) muss den übernommenen Händler „Aldi Süd“ zeigen – nicht nur „gespeichert ohne Fehler“."
        )

        // Beide Einträge referenzieren denselben, bewusst übernommenen Händler „Aldi Süd“ – die
        // strengere Prüfung, dass dabei kein zweiter, gleichnamiger Händler entsteht (K12,
        // unterscheidbar nur über einen anschließend abweichenden Namen), deckt
        // `ErfassungUITests.testHaendlerVorschlagMitExaktemNamenGefolgtVonWeitererEingabeLegtNeuenHaendlerAn` ab.
    }

    // MARK: - Ungültige Betrags-/Datumszustände

    /// F-03 („0 EUR und negative Beträge sind ungültig") wird proaktiv verhindert statt nachträglich
    /// mit einer Fehlermeldung quittiert: Ungültige Beträge lassen sich in dieser App nicht zum
    /// Speichern bringen, weil Schnellkategorien und „Weitere Details" deaktiviert bleiben. Diese
    /// deutschsprachig beschrifteten, sichtbar inaktiven Bedienelemente sind die tatsächliche
    /// Nutzer-Rückmeldung – ein zusätzlicher Alarmdialog für einen Zustand, der gar nicht erst zum
    /// Speicherversuch führen kann, wäre redundant.
    @MainActor
    func testUngueltigerBetragHaeltSchnellerfassungGesperrt() throws {
        let app = starteAppNachEinrichtung()

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        let weitereDetails = app.buttons["erfassung.weitere_details"]
        let lebensmittel = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'erfassung.schnellkategorie.'")
        ).firstMatch

        for ungueltig in ["0", "0,00", "abc"] {
            betragFeld.tap()
            betragFeld.typeText(ungueltig)
            // Das Feld ist vor jeder Eingabe leer, also wären `weitereDetails`/`lebensmittel` auch
            // ohne jede Eingabe deaktiviert – ohne diesen Nachweis, dass der ungültige Text tatsächlich
            // im Feld angekommen ist, prüfte die folgende Sperr-Assertion nichts Spezifisches zu
            // „\(ungueltig)“.
            XCTAssertEqual(
                betragFeld.value as? String, ungueltig,
                "Die Eingabe „\(ungueltig)“ muss im Feld angekommen sein, bevor die Sperre geprüft wird.")
            XCTAssertFalse(weitereDetails.isEnabled, "„\(ungueltig)“ muss als ungültiger Betrag gelten (F-03).")
            XCTAssertFalse(lebensmittel.isEnabled, "„\(ungueltig)“ darf keine Schnellkategorie aktivieren (F-03).")
            // Feld für den nächsten Fall leeren.
            if let text = betragFeld.value as? String, !text.isEmpty {
                betragFeld.typeText(String(repeating: "\u{8}", count: text.count))
            }
        }
    }

    /// Dieselbe strukturelle Verhinderung im Detailformular: Wird ein zunächst gültiger Betrag nach
    /// dem Öffnen auf einen ungültigen Wert geändert, wird „Speichern" gesperrt, bevor überhaupt ein
    /// Speicherversuch stattfindet.
    @MainActor
    func testUngueltigerBetragImDetailformularSperrtSpeichern() throws {
        let app = starteAppNachEinrichtung()

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("15,00")
        app.buttons["erfassung.weitere_details"].tap()

        let kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()
        app.element(mitText: "Sonstiges").tap()

        let detailBetragFeld = app.textFields["erfassung.detail.betrag"]
        XCTAssertTrue(detailBetragFeld.waitForExistence(timeout: 2))
        let speichern = app.buttons["erfassung.detail.speichern"]
        XCTAssertTrue(speichern.isEnabled, "Mit gültigem Betrag und gewählter Kategorie muss Speichern nutzbar sein.")

        detailBetragFeld.tap()
        if let text = detailBetragFeld.value as? String, !text.isEmpty {
            detailBetragFeld.typeText(String(repeating: "\u{8}", count: text.count))
        }
        detailBetragFeld.typeText("0")

        XCTAssertFalse(speichern.isEnabled, "Ein auf „0“ geänderter Betrag muss Speichern sofort sperren (F-03).")
    }

    /// F-02 („eine tatsächliche Ausgabe ist niemals für die Zukunft datiert") wird ebenfalls
    /// strukturell verhindert: Der Kalendermonat kann über den Monatswechsel des `DatePicker` nicht
    /// über den aktuellen Monat hinaus vorwärts navigiert werden.
    @MainActor
    func testDatePickerErlaubtKeineZukuenftigenMonate() throws {
        let app = starteAppNachEinrichtung()

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("15,00")
        app.buttons["erfassung.weitere_details"].tap()

        let datumsauswahl = app.buttons["Datumsauswahl"]
        XCTAssertTrue(datumsauswahl.waitForExistence(timeout: 3))
        datumsauswahl.tap()

        let naechsterMonat = app.buttons["DatePicker.NextMonth"]
        XCTAssertTrue(naechsterMonat.waitForExistence(timeout: 2))
        XCTAssertFalse(
            naechsterMonat.isEnabled,
            "Im aktuellen Kalendermonat darf kein zukünftiger Monat anwählbar sein (F-02)."
        )
    }
}
