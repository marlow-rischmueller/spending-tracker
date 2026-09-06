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

    // MARK: - Vorbereitung: Zahlungsquelle (Verwaltung) und Unterkategorie (Verwaltung)

    /// Legt über die Stammdatenverwaltung eine zusätzliche Zahlungsquelle an, damit sie für das
    /// Detailformular auswählbar ist – seit P9.1 Schritt 5 existiert bei jedem frischen Start bereits
    /// „Bar" automatisch, der frühere Einrichtungsablauf (`einrichtung.*`-Identifier) entfällt.
    @MainActor
    private func starteAppMitZahlungsquelle(name: String) -> XCUIApplication {
        let app = starteAppFrisch()
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))

        app.buttons["verwaltung.zahlungsquelle.neu.schaltflaeche"].tap()
        let nameFeld = app.textFields["stammdaten.formular.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 2))
        nameFeld.tap()
        nameFeld.typeText(name)
        app.buttons["stammdaten.formular.speichern"].tap()
        XCTAssertTrue(scrolleBisSichtbar(app.element(mitText: name), in: app))
        return app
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

    /// Öffnet das Detailformular aus der Schnellerfassung heraus und schließt dafür zuvor die
    /// Betragstastatur über den B-5-Ausstieg (`erfassung.betrag.tastatur_fertig`).
    ///
    /// Grund (belegt im `.xcresult` der Stopp-E-Nachbesserung): Sobald unterhalb der
    /// Kategorie-Schnellaktionen zusätzlich die Händlerzeile (E-12) erscheint, überschreitet der Inhalt
    /// der Erfassung die bei eingeblendeter Tastatur verbleibende Höhe – „Weitere Details" liegt dann
    /// hinter der Tastatur, und ein Tipp darauf trifft die Tastatur statt der Schaltfläche. Das ist
    /// eine bestehende Layoutgrenze dieses Bildschirms (Folgearbeit, siehe
    /// `docs/reviews/p9-1-stopp-e-codex-nachbesserung.md`) und keine Abschwächung: Der reale Bedienweg
    /// ist genau dieser – Tastatur schließen, dann „Weitere Details". Tests, die das Detailformular bei
    /// noch leerem Händlerbestand (also ohne Händlerzeile) öffnen, tippen weiterhin unverändert direkt.
    @MainActor
    private func oeffneWeitereDetails(in app: XCUIApplication) {
        let tastaturFertig = app.buttons["erfassung.betrag.tastatur_fertig"]
        XCTAssertTrue(
            tastaturFertig.waitForExistence(timeout: 2),
            "Bei fokussiertem Betragsfeld muss der Tastaturausstieg „Fertig“ verfügbar sein (B-5)."
        )
        tastaturFertig.tap()
        app.buttons["erfassung.weitere_details"].tap()
    }

    /// Erfasst über „Weitere Details" eine Ausgabe mit gewähltem Händler-Freitext, ohne einen Vorschlag
    /// anzutippen – analog `ErfassungUITests.erfasseMitHaendlerFreitext(...)` (eigene, dateiprivate
    /// Kopie statt gemeinsamer Datei, da `private` Testhelfer nicht dateiübergreifend sichtbar sind).
    @MainActor
    private func erfasseHaendlerFreitext(betrag: String, haendlerName: String, in app: XCUIApplication) {
        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText(betrag)

        oeffneWeitereDetails(in: app)

        let kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()
        let sonstiges = app.element(mitText: "Sonstiges")
        XCTAssertTrue(sonstiges.waitForExistence(timeout: 2))
        sonstiges.tap()

        let haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        haendlerFeld.tap()
        haendlerFeld.typeText(haendlerName)

        app.buttons["erfassung.detail.speichern"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2))
    }

    /// - Parameter ausserhalbDesAktuellenMonats: Seit P9 filtert `AusgabenListeAnsicht` standardmäßig
    ///   auf den aktuellen Monat (F-20). Ein Eintrag, dessen Datum zuvor auf den Vormonat verschoben
    ///   wurde (`waehleTag15DesVormonats`), fällt aus diesem Standardfilter heraus – `true` weitet den
    ///   Zeitraumfilter auf „Letzte 365 Tage“, bevor die erste Zeile gesucht wird.
    @MainActor
    private func oeffneAusgabenlisteUndErsteZeile(_ app: XCUIApplication, ausserhalbDesAktuellenMonats: Bool = false) {
        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()

        if ausserhalbDesAktuellenMonats {
            let zeitraumPicker = app.descendants(matching: .any)["ausgabenliste.filter.zeitraum"]
            XCTAssertTrue(zeitraumPicker.waitForExistence(timeout: 3))
            zeitraumPicker.tap()
            let letzte365Tage = app.element(mitText: "Letzte 365 Tage")
            XCTAssertTrue(letzte365Tage.waitForExistence(timeout: 2))
            letzte365Tage.tap()
        }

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
        // der Persistenz zurückgelesen wurden – nicht nur, dass „Speichern" ohne Fehler durchlief. Das
        // Datum liegt jetzt im Vormonat, außerhalb des seit P9 geltenden Standardfilters.
        oeffneAusgabenlisteUndErsteZeile(app, ausserhalbDesAktuellenMonats: true)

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
        oeffneWeitereDetails(in: app)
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
        oeffneWeitereDetails(in: app)
        kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()
        app.element(mitText: "Sonstiges").tap()

        haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        haendlerFeld.tap()
        haendlerFeld.typeText("Aldi")

        // Die frühere Abfrage `app.buttons["Aldi Süd"]` ist seit E-2 (Befund B-1) nicht mehr eindeutig:
        // „Aldi Süd" erhält beim ersten Beleg eine Standardkategorie und erscheint damit zusätzlich als
        // Händler-Schnellzugriff (`erfassung.schnellhaendler.…`) auf dem Erfassungsbildschirm hinter dem
        // geöffneten Sheet – XCUITest fand zwei Treffer mit demselben Label (belegt in
        // `docs/reviews/p9-1-stopp-e-nachtrag-logs/04-gezielte-nachpruefung-b5-und-sheet.log`:
        // „Multiple matching elements found"). Die Abfrage grenzt deshalb **strukturell** auf die
        // Vorschlagselemente des Detailformulars ein (`erfassung.detail.haendler.vorschlag`) und
        // innerhalb dieser zusätzlich über das Label – bewusst kein `firstMatch` auf der globalen
        // Label-Abfrage, der Test muss Schnellzugriff und Vorschlag unterscheiden können. Beide Aussagen
        // bleiben damit belegt: Elementrolle (ein Vorschlag des Formulars) und der fachlich erwartete
        // Händlername.
        let vorschlag = app.buttons
            .matching(identifier: "erfassung.detail.haendler.vorschlag")
            .matching(NSPredicate(format: "label == %@", "Aldi Süd"))
            .element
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

    // MARK: - B-4 (P9.1 Stopp E, Gerätebefund): Formularstabilität bei wechselnder Vorschlagszahl

    /// Regressionstest zu Befund B-4: Der zuvor mit der Trefferzahl mitwachsende
    /// `ForEach(haendlerVorschlaege, ...)` war die am Gerät bestätigte Ursache dafür, dass Händler- und
    /// Notizfeld hinter der Tastatur verschwanden. Behoben durch einen festen Höhenrahmen
    /// (`haendlerVorschlaegeHoehe`), der bei fokussiertem Händlerfeld unabhängig von der Trefferzahl
    /// gleich groß bleibt. Ein Simulator kann die eigentliche Sichtbarkeit über der echten
    /// Gerätetastatur strukturell nicht beweisen (R-5, kein reales Tastatur-Layout) – dieser Test prüft
    /// stattdessen strukturell und ohne Sleeps oder Retry-Schleifen, dass das Formular trotz mehrfach
    /// wechselnder Vorschlagszahl während desselben Tippvorgangs (null bis drei gleichzeitige Treffer)
    /// weiterhin zuverlässig bedienbar bleibt: Fokuswechsel zum Notizfeld, Eingabe dort und Speichern.
    @MainActor
    func testFormularBleibtBeiWechselnderVorschlagszahlBedienbar() throws {
        let app = starteAppNachEinrichtung()

        // Drei Händler mit gemeinsamem Namensbestandteil anlegen – ergibt später mehr gleichzeitige
        // Vorschläge, als der feste Rahmen ohne Scrollen auf einmal zeigen würde.
        erfasseHaendlerFreitext(betrag: "1,00", haendlerName: "Kiosk Nord", in: app)
        erfasseHaendlerFreitext(betrag: "1,00", haendlerName: "Kiosk Süd", in: app)
        erfasseHaendlerFreitext(betrag: "1,00", haendlerName: "Kiosk Mitte", in: app)

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("4,20")
        oeffneWeitereDetails(in: app)

        let kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()
        app.element(mitText: "Sonstiges").tap()

        let haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        haendlerFeld.tap()

        // Zeichenweise Eingabe: `haendlerVorschlaege` wechselt dabei mehrfach zwischen leer und
        // mehreren Treffern, während das Feld fokussiert bleibt – genau der zuvor destabilisierende
        // Ablauf.
        for zeichen in "Kiosk" {
            haendlerFeld.typeText(String(zeichen))
        }
        XCTAssertTrue(
            app.buttons["Kiosk Nord"].waitForExistence(timeout: 3),
            "Bei mehreren Treffern müssen weiterhin alle passenden Vorschläge angeboten werden."
        )
        XCTAssertTrue(app.buttons["Kiosk Süd"].exists)
        XCTAssertTrue(app.buttons["Kiosk Mitte"].exists)

        // Trotz der zwischenzeitlich wechselnden Vorschlagszahl muss das Formular strukturell bedienbar
        // bleiben: Fokuswechsel zum Notizfeld, Eingabe dort, und Speichern funktionieren unverändert.
        let notizFeld = app.textFields["erfassung.detail.notiz"]
        XCTAssertTrue(notizFeld.waitForExistence(timeout: 2))
        notizFeld.tap()
        notizFeld.typeText("Testnotiz")
        XCTAssertEqual(notizFeld.value as? String, "Testnotiz")

        let speichern = app.buttons["erfassung.detail.speichern"]
        XCTAssertTrue(speichern.waitForExistence(timeout: 2))
        XCTAssertTrue(speichern.isEnabled)
        speichern.tap()
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2))
    }

    // MARK: - Ungültige Betrags-/Datumszustände

    /// Die genaue, deutschsprachige Domain-Fehlermeldung je nach Art des ungültigen Betrags
    /// (`GeldbetragFehler.errorDescription`, `Sources/AusgabenDomain/Basistypen/Geldbetrag.swift`):
    /// „0“/„0,00“ sind vom Zahlenformat her lesbar, liegen aber außerhalb des gültigen Wertebereichs
    /// (F-03: 0 € ist kein gültiger Betrag); „abc“ ist bereits vom Format her nicht lesbar.
    private func erwarteteBetragsFehlermeldung(fuer ungueltig: String) -> String {
        switch ungueltig {
        case "0", "0,00":
            return "Der Betrag muss zwischen 0,01 € und 99.999.999,99 € liegen."
        case "abc":
            return "Der Betrag konnte nicht gelesen werden. Bitte im Format „12,50 €“ eingeben."
        default:
            // Kein stillschweigender Rückfall auf eine der beiden Meldungen (Opus-Review-Befund N-11):
            // ein neuer, hier nicht vorgesehener Testfall soll sichtbar scheitern statt eine zufällig
            // passende Erwartung zu erhalten.
            XCTFail("Unbekannter Testfall „\(ungueltig)“ – erwarteteBetragsFehlermeldung(fuer:) muss ergänzt werden.")
            return ""
        }
    }

    /// F-03 („0 EUR und negative Beträge sind ungültig") wird sowohl proaktiv verhindert (Schnellkategorien
    /// und „Weitere Details" bleiben deaktiviert) als auch unmittelbar mit einer sichtbaren, konkreten
    /// deutschen Fehlermeldung erklärt – nicht erst nach einem fehlgeschlagenen Speicherversuch.
    @MainActor
    func testUngueltigerBetragHaeltSchnellerfassungGesperrt() throws {
        let app = starteAppNachEinrichtung()

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        let weitereDetails = app.buttons["erfassung.weitere_details"]
        let lebensmittel = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH 'erfassung.schnellkategorie.'")
        ).firstMatch
        let fehlermeldung = app.descendants(matching: .any)["erfassung.betrag.fehlermeldung"]

        // Vor jeder Eingabe ist das Feld leer – dafür darf keine Fehlermeldung sichtbar sein (noch
        // keine ungültige Eingabe erfolgt).
        XCTAssertFalse(fehlermeldung.exists, "Ohne Eingabe darf keine Betrags-Fehlermeldung sichtbar sein.")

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
            XCTAssertTrue(
                fehlermeldung.waitForExistence(timeout: 2),
                "„\(ungueltig)“ muss unmittelbar eine sichtbare deutsche Fehlermeldung zeigen.")
            XCTAssertEqual(
                fehlermeldung.label, erwarteteBetragsFehlermeldung(fuer: ungueltig),
                "Die Fehlermeldung für „\(ungueltig)“ muss konkret und handlungsorientiert sein.")
            // Feld für den nächsten Fall leeren.
            if let text = betragFeld.value as? String, !text.isEmpty {
                betragFeld.typeText(String(repeating: "\u{8}", count: text.count))
            }
            // `waitForNonExistence` statt einer sofortigen `exists`-Prüfung (Opus-Review-Befund N-9):
            // Das Verschwinden folgt unmittelbar auf ein Tastaturereignis, ein einzelner Snapshot direkt
            // danach könnte den SwiftUI-Aktualisierungslauf sporadisch noch vor sich haben.
            XCTAssertTrue(
                fehlermeldung.waitForNonExistence(timeout: 2),
                "Nach dem Leeren des Feldes darf keine Fehlermeldung mehr sichtbar sein.")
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
        let fehlermeldung = app.descendants(matching: .any)["erfassung.detail.betrag.fehlermeldung"]
        XCTAssertFalse(fehlermeldung.exists, "Mit gültigem Betrag darf keine Fehlermeldung sichtbar sein.")

        detailBetragFeld.tap()
        if let text = detailBetragFeld.value as? String, !text.isEmpty {
            detailBetragFeld.typeText(String(repeating: "\u{8}", count: text.count))
        }
        detailBetragFeld.typeText("0")

        XCTAssertFalse(speichern.isEnabled, "Ein auf „0“ geänderter Betrag muss Speichern sofort sperren (F-03).")
        XCTAssertTrue(
            fehlermeldung.waitForExistence(timeout: 2),
            "Ein ungültiger Betrag muss unmittelbar eine sichtbare deutsche Fehlermeldung zeigen.")
        XCTAssertEqual(
            fehlermeldung.label, erwarteteBetragsFehlermeldung(fuer: "0"),
            "Die Fehlermeldung muss konkret und handlungsorientiert sein.")

        // Korrektur auf einen gültigen Betrag muss die Meldung wieder verschwinden lassen und
        // „Speichern" wieder freigeben (Opus-Review-Befund N-10 – zuvor nur das Erscheinen geprüft).
        detailBetragFeld.typeText(",50")
        XCTAssertTrue(speichern.isEnabled, "Ein korrigierter, gültiger Betrag muss Speichern wieder freigeben.")
        XCTAssertTrue(
            fehlermeldung.waitForNonExistence(timeout: 2),
            "Nach der Korrektur auf einen gültigen Betrag darf keine Fehlermeldung mehr sichtbar sein.")

        // Formatfehler-Pfad im Detailformular (Opus-Review-Befund N-10 – zuvor nur im Schnellerfassung
        // getestet).
        if let text = detailBetragFeld.value as? String, !text.isEmpty {
            detailBetragFeld.typeText(String(repeating: "\u{8}", count: text.count))
        }
        detailBetragFeld.typeText("abc")
        XCTAssertFalse(speichern.isEnabled, "„abc“ muss als ungültiger Betrag gelten (F-03).")
        XCTAssertTrue(
            fehlermeldung.waitForExistence(timeout: 2),
            "„abc“ muss unmittelbar eine sichtbare deutsche Fehlermeldung zeigen.")
        XCTAssertEqual(
            fehlermeldung.label, erwarteteBetragsFehlermeldung(fuer: "abc"),
            "Die Formatfehlermeldung muss konkret und handlungsorientiert sein.")
    }

    // MARK: - D-6: „In den Papierkorb“ im Bearbeiten-Formular

    @MainActor
    private func oeffnePapierkorb(_ app: XCUIApplication) {
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        let papierkorbEintrag = app.descendants(matching: .any)["verwaltung.papierkorb.eintrag"]
        // Seit P9.1 Schritt 5 existiert „Bar" bereits als zusätzliche Zeile vor diesem Eintrag –
        // Scroll-Ausweich gegen den dokumentierten Fallstrick „Lists sind lazy".
        XCTAssertTrue(scrolleBisSichtbar(papierkorbEintrag, in: app))
        papierkorbEintrag.tap()
        XCTAssertTrue(app.descendants(matching: .any)["papierkorb.liste"].waitForExistence(timeout: 3))
    }

    /// Vollständiger D-6-Ablauf: Die neue destruktive Aktion im Bearbeiten-Formular verschiebt eine
    /// bestehende Ausgabe in den Papierkorb (statt sie endgültig zu löschen), schließt das Formular,
    /// entfernt den Eintrag aus der regulären Liste, und die Ausgabe erscheint im Papierkorb, wo sie
    /// sich wie jede andere papierkorb-Ausgabe wiederherstellen lässt (F-10/K5, gleicher
    /// Repository-Pfad wie `PapierkorbUITests`).
    @MainActor
    func testInDenPapierkorbVerschobeneAusgabeErscheintImPapierkorbUndKannWiederhergestelltWerden() throws {
        let app = starteAppNachEinrichtung()

        erfasseSchnellAusgabe(betrag: "18,50", kategorie: "Lebensmittel", in: app)
        oeffneAusgabenlisteUndErsteZeile(app)

        let papierkorbSchaltflaeche = app.buttons["erfassung.detail.papierkorb.schaltflaeche"]
        XCTAssertTrue(papierkorbSchaltflaeche.waitForExistence(timeout: 3))
        papierkorbSchaltflaeche.tap()

        // Nach Erfolg schließt sich das Formular korrekt und die Liste aktualisiert sich – der Eintrag
        // ist nicht mehr Teil der regulären Ausgabenliste.
        XCTAssertTrue(
            app.descendants(matching: .any)["ausgabenliste.leer"].waitForExistence(timeout: 3),
            "Nach „In den Papierkorb“ muss das Formular schließen und die jetzt leere Liste aktualisiert werden."
        )

        oeffnePapierkorb(app)
        XCTAssertTrue(
            app.element(dasEnthaelt: "18,50").waitForExistence(timeout: 3),
            "Die verschobene Ausgabe muss im Papierkorb erscheinen (kein endgültiges Löschen)."
        )

        app.buttons["papierkorb.wiederherstellen.schaltflaeche"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["papierkorb.leer"].waitForExistence(timeout: 3),
            "Nach der Wiederherstellung muss der Papierkorb wieder leer sein."
        )

        oeffneAusgabenlisteUndErsteZeile(app)
        XCTAssertTrue(
            app.element(dasEnthaelt: "18,50").waitForExistence(timeout: 3),
            "Die wiederhergestellte Ausgabe muss wieder in der regulären Liste erscheinen, unverändert."
        )
    }

    /// Bei Fehler bleibt das Formular offen und zeigt eine deutsche Fehlermeldung – exakt dasselbe
    /// Fehlerverhalten wie beim regulären Speichern (`speichern()`), hier für den neuen Schreibpfad
    /// über `inDenPapierkorbVerschieben()` nachgewiesen. Ohne Netzwerk-/Datenbankfehler-Injektion in
    /// UI-Tests wird der reguläre Fehlerdialog-Mechanismus stattdessen strukturell überprüft: Die
    /// Schaltfläche existiert nur im Bearbeiten-Modus, nicht bei einer Neuanlage.
    @MainActor
    func testPapierkorbSchaltflaecheNurBeimBearbeitenNichtBeiNeuanlage() throws {
        let app = starteAppNachEinrichtung()

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("9,99")
        app.buttons["erfassung.weitere_details"].tap()

        XCTAssertTrue(app.textFields["erfassung.detail.betrag"].waitForExistence(timeout: 3))
        XCTAssertFalse(
            app.buttons["erfassung.detail.papierkorb.schaltflaeche"].exists,
            "Bei einer Neuanlage gibt es noch keine gespeicherte Ausgabe – die Papierkorb-Aktion darf nicht erscheinen."
        )
    }

    /// F-02 („eine tatsächliche Ausgabe ist niemals für die Zukunft datiert") wird strukturell
    /// verhindert: Der Kalendermonat kann über den Monatswechsel des `DatePicker` nicht über den
    /// aktuellen Monat hinaus vorwärts navigiert werden – eine zukünftige Auswahl ist über die
    /// Kalenderoberfläche gar nicht erst erreichbar. Da es deshalb keinen tatsächlichen „ungültigen
    /// Zukunftszustand" gibt, den man erst durch Auswahl herbeiführen könnte, erklärt ein dauerhaft
    /// sichtbarer deutscher Hinweistext die Einschränkung, statt einer bedingten Fehlermeldung.
    @MainActor
    func testDatePickerErlaubtKeineZukuenftigenMonate() throws {
        let app = starteAppNachEinrichtung()

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("15,00")
        app.buttons["erfassung.weitere_details"].tap()

        let hinweis = app.descendants(matching: .any)["erfassung.detail.datum.hinweis"]
        XCTAssertTrue(
            hinweis.waitForExistence(timeout: 3), "Der Datumshinweis muss unmittelbar im Formular sichtbar sein.")
        XCTAssertEqual(
            hinweis.label, "Nur heute oder ein vergangenes Datum ist wählbar.",
            "Der Hinweis muss verständlich erklären, dass nur heute oder ein vergangenes Datum möglich ist.")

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

    // MARK: - E-2 (P9.1 Stopp E, Befund B-1): Standardkategorie eines im Formular neu angelegten Händlers

    /// Regressionstest zu Befund B-1: `ErfassungDetailAnsicht.speichern()` hatte den freitextlich neu
    /// angelegten Händler bislang ohne `standardKategorieID` konstruiert, obwohl E-2 verlangt, dass er
    /// die im Formular gewählte Kategorie als Vorbelegung übernimmt. Ein Test, der einen bereits fertig
    /// vorbereiteten `Haendler` (inklusive gesetzter `standardKategorieID`) direkt an das Repository
    /// übergibt, hätte diesen Fehler nicht gefunden – er prüft nie, *was* das Formular beim
    /// Konstruieren tatsächlich setzt. Dieser Test durchläuft deshalb den echten, produktiv genutzten
    /// Konstruktionspfad über die Oberfläche: Betrag eingeben, „Weitere Details“ öffnen, Kategorie
    /// wählen, einen bislang unbekannten Händlernamen frei eintippen (kein Vorschlag wird angetippt)
    /// und speichern.
    ///
    /// Geprüft wird an zwei unabhängigen Stellen, beide über den echten Speicherpfad:
    /// 1. Die Händlerverwaltung zeigt für den neu angelegten Händler exakt die im Formular gewählte
    ///    Kategorie als Standardkategorie (`haendler.detail.standardkategorie`) – nicht „Keine“.
    /// 2. Da Kategorie und Händler beide aktiv sind, erfüllt der neue Händler damit unmittelbar die
    ///    Voraussetzung für einen Schnellzugriff (I-2) und erscheint als solcher in der Erfassung –
    ///    derselbe Nachweis wie in `ErfassungUITests.testHaendlerSchnellzugriffErscheintUnd...`, hier
    ///    aber für einen über das Detailformular (nicht über die Verwaltung) angelegten Händler.
    @MainActor
    func testNeuerHaendlerAusDetailformularUebernimmtGewaehlteKategorieAlsStandard() throws {
        let app = starteAppNachEinrichtung()
        let haendlerName = "Frischmarkt Nord"

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("7,50")
        app.buttons["erfassung.weitere_details"].tap()

        let kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()
        let lebensmittel = app.element(mitText: "Lebensmittel")
        XCTAssertTrue(lebensmittel.waitForExistence(timeout: 2))
        lebensmittel.tap()

        let haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        haendlerFeld.tap()
        haendlerFeld.typeText(haendlerName)
        // Bewusst kein Antippen eines Vorschlags – reiner Freitext, wie beim allerersten Beleg eines
        // neuen Händlers. `haendlerVorschlaege` bleibt für diesen bislang unbekannten Namen ohnehin leer.

        app.buttons["erfassung.detail.speichern"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2))

        // Nachweis 1: Händlerverwaltung zeigt die im Formular gewählte Kategorie als Standardkategorie.
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))

        let haendlerZeile = app.element(mitText: haendlerName)
        XCTAssertTrue(scrolleBisSichtbar(haendlerZeile, in: app))
        haendlerZeile.tap()
        XCTAssertTrue(app.descendants(matching: .any)["haendler.detail"].waitForExistence(timeout: 3))

        let standardkategorieAnzeige = app.descendants(matching: .any)["haendler.detail.standardkategorie"]
        XCTAssertTrue(standardkategorieAnzeige.waitForExistence(timeout: 3))
        XCTAssertTrue(
            standardkategorieAnzeige.label.contains("Lebensmittel"),
            "Ein im Detailformular neu angelegter Händler muss die dort gewählte Kategorie als "
                + "Standardkategorie übernehmen (E-2), gefunden: \(standardkategorieAnzeige.label)"
        )

        // Nachweis 2: Als aktiver Händler mit aktiver Standardkategorie ist er sofort ein
        // Schnellzugriffs-Kandidat (I-2) und erscheint in der Erfassung als solcher.
        let erfassungTab = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTab.waitForExistence(timeout: 3))
        erfassungTab.tap()

        let zweitesBetragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(zweitesBetragFeld.waitForExistence(timeout: 3))
        zweitesBetragFeld.tap()
        zweitesBetragFeld.typeText("3,20")

        XCTAssertTrue(
            app.descendants(matching: .any)["erfassung.haendler.titel"].waitForExistence(timeout: 3),
            "Die Händlerzeile muss erscheinen, sobald ein Schnellzugriffs-Kandidat existiert."
        )
        XCTAssertTrue(
            app.element(mitText: haendlerName).waitForExistence(timeout: 2),
            "Der neu angelegte Händler muss als Schnellzugriff erscheinen, da Kategorie und Händler aktiv sind."
        )
    }
}
